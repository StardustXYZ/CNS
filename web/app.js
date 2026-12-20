// CNS (Chi Ni Sindimu) – app for the phone (and the PC).
// Pages are chosen by the hash (#/, #/recuperando, …), as in CNV's phone version: the
// menu stays on one line and a sideways swipe moves to the next or previous page.
// Every Google account has its own lists in Firebase (utenti/{code}/artisti); artists are
// found on Deezer. (A module: strict mode is implied.)
import { artistIdFromLink, fansLabel, getArtist, getDiscography, safeUrl, searchArtists } from "./deezer.js";
import { KINDS, arrange, countKinds, groupReleases, releaseFromApi, spotifySearchUrl } from "./discografia.js";
import { DEFAULT_KINDS, LISTENED, NOT_MINE, SKIPPED, hiddenGroups, mark, markUpTo, marksByKey, progress, queueOf, undoLast, unmark, visibleGroups } from "./segnalibro.js";
import { ask, bookmarkBar, cover, dayOf, esc, icon, kindTag, links, longDate, pageStatus, photo, sheet, shortDate, vinyl, yearOf } from "./ui.js";
import { backupFileName, buildBackup, parseBackup } from "./copia.js";
import {
    addArtist, explainError, removeArtist, removeNovita, deleteAccount, forgetEmail, restoreArtists, saveSettings, signIn, signOutUser, startFirebase,
    updateArtist, watchAnteprime, watchArtists, watchDocument, watchNovita,
} from "./firebase.js";

const BUILD = "__BUILD__"; // replaced by app/build_site.py with the build time
const SWIPE_MIN = 70;      // px sideways to change page
const SWIPE_EDGE = 24;     // touches starting this close to the screen edge are Android's "back" gesture
const SEARCH_DELAY_MS = 350; // wait for a pause in typing before asking Deezer
const STALE_CHECK_HOURS = 9; // the check runs every 3 hours: after 9 the app warns
const DISCOGRAPHY_FRESH_HOURS = 6; // a discography saved on the phone is asked again to Deezer after this

const PAGES = [
    { path: "/", key: "controllare", label: "Controllare", render: pageControllare },
    { path: "/recuperando", key: "recuperando", label: "Recuperando", render: pageRecuperando },
    { path: "/novita", key: "novita", label: "Novità", render: pageNovita },
    { path: "/impostazioni", key: "impostazioni", label: "Impostazioni", render: pageImpostazioni },
];
const LISTS = {
    controllare: { label: "Controllare", path: "/" },
    recuperando: { label: "Recuperando", path: "/recuperando" },
    archivio: { label: "Archivio", path: "/" },
};

let swipeDirection = ""; // "next" | "prev": slide-in of the page drawn after a swipe
let installPrompt = null; // Chrome's "add to home screen", when it offers it
// Sign-in: state "loading" | "ready" | "unavailable" (Firebase did not load, e.g. offline the first time)
const account = { state: "loading", user: null, error: "", busy: false };
// What GitHub last wrote (stato/github): state "idle" | "loading" | "ok" | "error"
let github = { state: "idle", data: null, error: "" };
// The account's artists: state "idle" | "loading" | "ok" | "error"
let artists = { state: "idle", list: [], error: "" };
// The account's settings (utenti/{uid}: the ntfy topic) and its Novità (written by GitHub)
let userSettings = { state: "idle", data: {}, error: "" };
let novita = { state: "idle", list: [], error: "" };
let anteprime = { state: "idle", list: [], error: "" }; // announced releases ("In arrivo"), written by GitHub
let ntfyTest = { state: "", message: "" }; // "Manda una prova": "" | "sending" | "ok" | "error"
let ntfyDraft = null; // what is being typed in the topic box (kept when the page is redrawn)
const backupStatus = { ok: true, message: "" }; // result of the last download or restore
const NOVITA_SEEN_KEY = "cns.novita.vista"; // when Novità was last opened on this phone (for the menu count)
const TOPIC_PATTERN = /^[A-Za-z0-9_-]{1,64}$/;
let stopWatching = [];
let copied = false; // "Copia codice" was just pressed
// Search on Deezer: state "idle" | "loading" | "ok" | "error"
const search = { query: "", state: "idle", results: [], error: "", timer: null, seq: 0 };
let actionError = ""; // a failed add/move/remove, shown on the page
let infoMessage = ""; // something done for the user (e.g. moved to Controllare at the end of a discography)
// Discographies from Deezer: artist id -> { state: "loading" | "ok" | "error", releases, savedAt, error }
const discographies = new Map();
// What the artist page shows: kind filter ("" = all) and order, per artist (default: oldest
// first in Recuperando, newest first elsewhere)
const discographyView = new Map();

// ------------------------------------------------------------------ helpers

const pad = (n) => String(n).padStart(2, "0");
const isoDay = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
/** "oggi alle 15:17", "3 feb alle 09:17". */
const dateTime = (d) => `${isoDay(d) === todayIso() ? "oggi" : shortDate(isoDay(d))} alle ${pad(d.getHours())}:${pad(d.getMinutes())}`;
const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`;
const openDetails = new Set(); // what is unfolded stays so when the page is drawn again
/** A part that unfolds: ``key`` tells it from the others. */
const fold = (key, cls, label, body) => `<details class="${cls}" data-fold="${esc(key)}"${openDetails.has(key) ? " open" : ""}>
    <summary>${icon("next", 16)}${esc(label)}</summary>${body}</details>`;
const byName = (a, b) => (a.nome || "").localeCompare(b.nome || "", "it", { sensitivity: "base" });
const savedArtist = (id) => artists.list.find((a) => a.id === String(id));
const inList = (lista) => artists.list.filter((a) => a.lista === lista).sort(byName);

function route() {
    const hash = location.hash.replace(/^#/, "") || "/";
    const [path, query] = hash.split("?");
    return { path, params: new URLSearchParams(query || "") };
}

/** The page to draw: a menu page, the search or an artist. ``tab`` is the menu entry to highlight. */
function currentView() {
    const { path, params } = route();
    if (path === "/cerca") {
        const lista = params.get("lista") === "recuperando" ? "recuperando" : "controllare";
        return { key: "cerca", tab: lista, label: "Aggiungi un artista", render: () => pageSearch(lista) };
    }
    if (path.startsWith("/artista/")) {
        const id = decodeURIComponent(path.slice("/artista/".length));
        const a = savedArtist(id);
        const tab = a?.lista === "recuperando" ? "recuperando" : "controllare";
        return { key: "artista", tab, label: a?.nome || "Artista", render: () => pageArtist(id) };
    }
    const page = PAGES.find((p) => p.path === path) || PAGES[0];
    return { ...page, tab: page.key };
}

function header(title, subtitle, action = "") {
    return `<div class="page-header"><h1>${esc(title)}</h1>${subtitle ? `<p>${esc(subtitle)}</p>` : ""}${action}</div>`;
}

/** The page in two parts: one after the other on the phone, side by side on the PC. */
const twoColumns = (side, main, cls = "") => `<div class="two ${cls}"><div class="side">${side}</div><div class="main">${main}</div></div>`;

function notices() {
    let text = infoMessage ? `<p class="notice" role="status">${esc(infoMessage)}</p>` : "";
    const problem = notAllowed()
        ? `Firebase non fa entrare il tuo account (${account.user.email || "senza email"}). Esci e rientra; se succede ancora, scrivi a chi gestisce CNS.`
        : actionError;
    if (problem) text += `<p class="notice bad" role="alert">${esc(problem)}</p>`;
    return text;
}

/** Signed in, but Firebase refuses everything (e.g. the rules are not published yet). */
const notAllowed = () => Boolean(account.user) && artists.state === "error" && artists.code === "permission-denied";

function buildLabel() {
    if (BUILD.startsWith("__")) return "versione di prova (non pubblicata)";
    const when = new Date(BUILD);
    if (Number.isNaN(when.getTime())) return `versione ${BUILD}`;
    return `versione del ${pad(when.getDate())}/${pad(when.getMonth() + 1)}/${when.getFullYear()} ${pad(when.getHours())}:${pad(when.getMinutes())}`;
}

// ------------------------------------------------------------------ before signing in

function pageWelcome() {
    if (account.state === "loading") return pageStatus({ title: "Controllo l’accesso…", detail: "Un momento.", disc: "spin" });
    if (account.state === "unavailable") {
        return pageStatus({ title: "Sei senza connessione", detail: "Riapri CNS quando sei online per accedere e vedere le tue liste.", disc: "red" });
    }
    return `<div class="status welcome">${vinyl()}<h1>Chi ni sindimu</h1>
        <p>Le uscite nuove degli artisti che segui e le discografie da recuperare, una uscita alla volta.</p>
        ${account.done ? `<p class="ok" role="status">${esc(account.done)}</p>` : ""}${account.error ? `<p class="error" role="alert">${esc(account.error)}</p>` : ""}
        <button class="btn primary add" data-action="sign-in"${account.busy ? " disabled" : ""}>${account.busy ? "Un momento…" : "Accedi con Google"}</button>
        <p>Le tue liste restano nel tuo spazio su Firebase. <a href="privacy.html">Privacy</a></p></div>`;
}

// ------------------------------------------------------------------ list pages

const marksOf = (a) => marksByKey(a.fatte || {});

/** The last release of an artist of Controllare: from the Novità or the discography saved here (nothing is downloaded). */
function latestRelease(a) {
    const marks = marksOf(a);
    const fresh = novita.list.filter((n) => n.artista_id === a.id)
        .filter((n) => marks[groupReleases([{ id: n.id, title: n.titolo, type: n.tipo, date: n.data }], a.nome)[0]?.key]?.s !== NOT_MINE)
        .sort((x, y) => (y.data || "").localeCompare(x.data || ""))[0];
    const releases = discographies.get(a.id)?.releases || readSavedDiscography(a.id)?.releases || [];
    const last = arrange(visibleGroups(groupReleases(releases, a.nome), marks), "", false)[0];
    if (fresh && (!last || (fresh.data || "") >= (last.date || ""))) {
        return { title: fresh.titolo, date: fresh.data, isNew: (fresh.notificata?.toMillis?.() || 0) > novitaSeen() };
    }
    return last ? { title: last.main.title, date: last.date, isNew: false } : null;
}

function artistCard(a) {
    const name = `<span class="name">${esc(a.nome)}</span>`;
    const card = (middle, after = "") => `<a class="artist" href="#/artista/${esc(a.id)}">${photo(a.foto, a.nome)}${middle}${after}</a>`;
    const simple = (detail, tag = "") => card(`<span class="grow">${name}${detail ? `<span class="detail">${detail}</span>` : ""}</span>${tag}${icon("next")}`);
    if (a.lista !== "controllare") {
        const { queue } = a.lista === "recuperando" ? artistQueue(a) : savedQueue(a);
        if (queue?.finished) return simple("Discografia finita");
        if (queue?.total) {
            const p = progress(queue);
            if (a.lista === "archivio") return simple(`${p.done} di ${p.total} ascoltate`);
            const { main, date } = queue.next;
            return card(`<span class="grow">${name}</span><span class="fraction">${p.done}<span>/${p.total}</span></span>`,
                `${bookmarkBar(p.done, p.total)}<span class="detail">Prossima: <b>${esc(main.title)}</b>${date ? ` · ${yearOf(date)}` : ""}</span>`);
        }
    }
    if (a.nota) return simple(`<i>${esc(a.nota)}</i>`);
    const last = a.lista === "controllare" ? latestRelease(a) : null;
    if (last) return simple(`${esc(last.title)}${last.date ? ` · ${esc(shortDate(last.date))}` : ""}`, last.isNew ? `<span class="tag">Nuova</span>` : "");
    return simple(a.fan ? esc(fansLabel(a.fan)) : "");
}

/** When GitHub last looked for new releases, and whether it is late. */
function checkStatus() {
    if (github.state === "loading") return "Leggo l’ultimo controllo…";
    if (github.state === "error") return `<span class="error">${esc(github.error)}</span>`;
    const when = github.data?.ultimo_contatto?.toDate?.();
    if (!when) return "Nessun controllo finora.";
    const late = Date.now() - when.getTime() > STALE_CHECK_HOURS * 36e5 // three runs in a row missing
        ? `<br><span class="warn">In ritardo: GitHub non controlla da più di ${STALE_CHECK_HOURS} ore.</span>` : "";
    return `Ultimo controllo ${esc(dateTime(when))}.${late}`;
}

/** Controllare and Recuperando: the artists in the list, with the button to add more. */
function listPage(lista, subtitle, empty, extra = "", after = "") {
    const list = inList(lista);
    const add = `<a class="btn primary add" href="#/cerca?lista=${lista}">${icon("add")}Aggiungi un artista</a>`;
    const side = header(LISTS[lista].label, subtitle, add.replace("add\"", "add add-top\"")) + notices() + (list.length ? extra : "");
    let main;
    if (artists.state === "error" && !notAllowed()) {
        main = pageStatus({ title: "Non riesco a leggere le liste", detail: artists.error, disc: "red",
            actions: `<button class="btn" data-action="reload">${icon("retry")}Riprova</button>` });
    } else if (list.length) main = `<div class="artists">${list.map(artistCard).join("")}</div>`;
    else if (artists.state === "loading") main = pageStatus({ title: "Carico le tue liste", detail: "Un momento.", disc: "spin" });
    else main = pageStatus({ ...empty, disc: "grey", actions: `<span class="only-phone">${add}</span>` });
    return twoColumns(side, main + after);
}

function pageControllare() {
    const archived = inList("archivio");
    const status = `<div class="card list-status"><span class="dot">${plural(inList("controllare").length, "artista", "artisti")}</span>
        <span class="faint">${checkStatus()}</span></div>`;
    return listPage("controllare", "Ti avviso quando esce qualcosa di nuovo.",
        { title: "Nessun artista da controllare", detail: "Aggiungi chi segui: ti avviso quando pubblica qualcosa." }, status,
        archived.length ? fold("archivio", "after-line", `Archivio (${archived.length})`,
            `<p class="muted">Niente avvisi per questi artisti.</p><div class="artists">${archived.map(artistCard).join("")}</div>`) : "");
}

function pageRecuperando() {
    return listPage("recuperando", "Le discografie che stai ascoltando, dall’inizio.",
        { title: "Niente da recuperare", detail: "Aggiungi un artista di cui vuoi ascoltare tutto, dal primo album." });
}

function pageNovita() {
    const coming = comingSoon();
    let side = header("Novità", "Le uscite nuove degli artisti in Controllare.") + notices();
    if (!TOPIC_PATTERN.test(userSettings.data.ntfy || "") && userSettings.state === "ok") {
        side += `<p class="muted">Per ricevere gli avvisi dal web scrivi il tuo argomento ntfy in <a href="#/impostazioni">Impostazioni</a>. Con l’app Android non serve.</p>`;
    }
    if (coming.length) side += `<h2 class="eyebrow aqua">In arrivo</h2>${coming.map(announcementCard).join("")}`;
    let main;
    if (novita.state === "error") main = pageStatus({ title: "Non riesco a leggere le Novità", detail: novita.error, disc: "red" });
    else if (novita.list.length) {
        main = `<div class="between"><h2 class="eyebrow">Uscite nuove</h2><button class="link" data-action="novita-clear">Svuota</button></div>
            <div class="releases grid">${novita.list.map(novitaRow).join("")}</div>`;
    } else if (novita.state === "loading") main = pageStatus({ title: "Carico le Novità", detail: "Un momento.", disc: "spin" });
    else main = pageStatus({ title: "Nessuna novità per ora", detail: "Quando un artista di Controllare pubblica qualcosa, la trovi qui.", disc: "grey" });
    return twoColumns(side, main);
}

// ------------------------------------------------------------------ In arrivo (announced releases)

const todayIso = () => { const d = new Date(); return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`; };

/** The announced releases from today on (of one artist, or all), soonest first. */
function comingSoon(artistId = null) {
    const today = todayIso();
    return anteprime.list
        .filter((a) => (a.data || "") >= today && (!artistId || a.artista_id === String(artistId)))
        .sort((a, b) => (a.data || "").localeCompare(b.data || "") || (a.titolo || "").localeCompare(b.titolo || ""));
}

function comingLabel(iso) {
    return iso === todayIso() ? "Esce oggi" : `Esce ${longDate(iso)}`;
}

const spotifyOf = (n) => safeUrl(n.spotify) || spotifySearchUrl(n.artista, n.titolo);

function announcementCard(n) {
    return `<div class="card coming"><div class="row">${cover(n.copertina, n.tipo, "mid")}
        <div class="grow">${kindTag(n.tipo)}<h2>${esc(n.titolo)}</h2><a href="#/artista/${esc(n.artista_id)}">${esc(n.artista)}</a></div></div>
        <p class="muted">${esc(comingLabel(n.data))}.${n.data === todayIso() ? "" : " Ti avviso quel giorno."}</p>
        ${links(["Spotify", spotifyOf(n)], ["Apple Music", n.link])}</div>`;
}

function comingSection(a) {
    return comingSoon(a.id).map((n) => `<div class="card row">${cover(n.copertina, n.tipo)}
        <div class="grow"><span class="tag aqua">In arrivo</span><p class="title"><b>${esc(n.titolo)}</b></p>
        <p class="muted">${esc(KINDS[n.tipo]?.label || "Uscita")} · ${esc(comingLabel(n.data).toLowerCase())}</p></div></div>`).join("");
}

function novitaRow(n) {
    const when = n.notificata?.toDate?.();
    return `<div class="novita">${cover(n.copertina, n.tipo, "mid")}
        <div class="grow"><p class="meta">${kindTag(n.tipo)}${esc(shortDate(n.data))}</p><p class="title">${esc(n.titolo)}</p>
            <a href="#/artista/${esc(n.artista_id)}">${esc(n.artista)}</a>
            ${when ? `<p class="faint">notificata ${isoDay(when) === todayIso() ? "" : "il "}${esc(dateTime(when))}</p>` : ""}
            ${links(["Spotify", spotifyOf(n)], ["Deezer", n.link])}</div></div>`;
}

/** How many Novità arrived since the page was last opened on this phone. */
function novitaSeen() {
    try { return Number(localStorage.getItem(NOVITA_SEEN_KEY)) || 0; } catch { return 0; /* private mode */ }
}

function unseenNovita() {
    const seen = novitaSeen();
    return novita.list.filter((n) => (n.notificata?.toMillis?.() || 0) > seen).length;
}

function markNovitaSeen() {
    try { localStorage.setItem(NOVITA_SEEN_KEY, String(Date.now())); } catch { /* private mode */ }
}

// ------------------------------------------------------------------ search

function pageSearch(lista) {
    return `<div class="narrow stack"><div class="only-pc">${header(`Aggiungi a ${LISTS[lista].label}`)}</div>
        <label class="search">${icon("search", 20)}<input type="search" id="search" value="${esc(search.query)}" placeholder="Nome o link di Deezer"
            aria-label="Cerca un artista su Deezer" autocomplete="off" enterkeyhint="search"></label>
        <p class="faint">Scrivi un nome, oppure incolla il link di un artista Deezer.</p>${notices()}
        <div id="results" aria-live="polite">${searchResults(lista)}</div></div>`;
}

function searchResults(lista) {
    if (search.state === "idle") return "";
    if (search.state === "loading") return `<p class="muted">Cerco su Deezer…</p>`;
    if (search.state === "error") return `<p class="error">${esc(search.error)}</p>`;
    if (!search.results.length) return `<p class="muted">Nessun artista trovato.</p>`;
    return search.results.map((a) => {
        const saved = savedArtist(a.id);
        const data = `data-action="add" data-id="${esc(a.id)}" data-lista="${lista}"`;
        let action = `<button class="btn small primary" ${data}>${icon("add")}Aggiungi</button>`;
        if (saved?.lista === lista) action = `<span class="ok row"><b>${icon("check", 16)} In lista</b></span>`;
        else if (saved) action = `<button class="btn small" ${data}>Sposta qui</button>`;
        return `<div class="artist-result row" style="padding:10px 0">${photo(a.picture, a.name)}
            <span class="grow"><b>${esc(a.name)}</b><br><span class="faint">${saved
                ? `Già in ${esc(LISTS[saved.lista]?.label || saved.lista)}`
                : `${esc(fansLabel(a.fans))} · ${plural(a.albums, "uscita", "uscite")}`}</span></span>${action}</div>`;
    }).join("");
}

function scheduleSearch() {
    clearTimeout(search.timer);
    const query = search.query.trim();
    if (!query) {
        search.state = "idle";
        search.results = [];
        render();
        return;
    }
    search.state = "loading";
    render();
    search.timer = setTimeout(() => runSearch(query), SEARCH_DELAY_MS);
}

async function runSearch(query) {
    const seq = ++search.seq; // a slower older answer must not replace a newer one
    try {
        const id = artistIdFromLink(query);
        const results = id ? [await getArtist(id)] : await searchArtists(query);
        if (seq !== search.seq) return;
        Object.assign(search, { state: "ok", results, error: "" });
    } catch (err) {
        if (seq !== search.seq) return;
        Object.assign(search, { state: "error", results: [], error: `Ricerca non riuscita: ${err.message}. Controlla la connessione e riprova.` });
    }
    render();
}

// ------------------------------------------------------------------ artist page

function pageArtist(id) {
    const a = savedArtist(id);
    if (!a) {
        if (artists.state === "loading") return pageStatus({ title: "Carico l’artista", detail: "Un momento.", disc: "spin" });
        return pageStatus({ title: "Artista non trovato", detail: "Non è nelle tue liste.", disc: "grey",
            actions: `<a class="btn" href="#/">Torna a Controllare</a>` });
    }
    const choices = Object.entries(LISTS).map(([key, { label }]) =>
        `<button data-action="move" data-id="${esc(a.id)}" data-lista="${key}" aria-pressed="${a.lista === key}">${label}</button>`).join("");
    const side = `<div class="hero">${photo(a.foto, a.nome, "big")}
            <div><h1>${esc(a.nome)}</h1>${a.fan ? `<p class="muted">${Number(a.fan).toLocaleString("it-IT")} fan</p>` : ""}
            ${links(["Spotify", `https://open.spotify.com/search/${encodeURIComponent(a.nome)}/artists`], ["Deezer", a.link])}</div></div>
        ${notices()}${comingSection(a)}
        ${a.lista === "recuperando" ? bookmarkSection(a) : ""}${a.lista === "controllare" ? alertsSection(a) : ""}
        <div class="section"><h2 class="eyebrow">Lista</h2><div class="segments" role="group" aria-label="Lista">${choices}</div></div>`;
    // The note and "Togli" come after the discography on the phone, under the list on the PC
    const last = (cls, idNota) => `<div class="stack ${cls}"><div class="section"><h2 class="eyebrow">Nota</h2>
        <textarea id="${idNota}" data-nota data-id="${esc(a.id)}" maxlength="500" rows="2" aria-label="Nota" placeholder="Ad esempio: aspetto il nuovo album">${esc(a.nota || "")}</textarea></div>
        <button class="btn outline" data-action="remove" data-id="${esc(a.id)}">${icon("remove")}Togli dalle liste</button></div>`;
    return twoColumns(side + last("only-pc", "nota-pc"), discographySection(a) + last("only-phone", "nota"), "wide-side");
}

// ------------------------------------------------------------------ discography

const cacheKey = (id) => `cns.discografia.${id}`;

function readSavedDiscography(id) {
    try {
        const saved = JSON.parse(localStorage.getItem(cacheKey(id)));
        return saved && Array.isArray(saved.releases) ? saved : null;
    } catch {
        return null;
    }
}

function saveDiscography(id, releases, savedAt) {
    try {
        localStorage.setItem(cacheKey(id), JSON.stringify({ releases, savedAt }));
    } catch { /* full or private mode: it is just asked again next time */ }
}

/** The artist's discography: the copy on the phone at once, then Deezer if the copy is old or missing. */
function ensureDiscography(id, force = false) {
    let entry = discographies.get(id);
    if (!entry) {
        const saved = readSavedDiscography(id);
        entry = saved ? { state: "ok", releases: saved.releases, savedAt: saved.savedAt, error: "" } : { state: "idle", releases: [], savedAt: null, error: "" };
        discographies.set(id, entry);
    }
    const fresh = entry.savedAt && Date.now() - new Date(entry.savedAt).getTime() < DISCOGRAPHY_FRESH_HOURS * 36e5;
    const justFailed = entry.failedAt && Date.now() - entry.failedAt < 60 * 1000; // no retry loop when Deezer is down
    if (entry.loading || ((fresh || justFailed) && !force)) return entry;
    entry.loading = true;
    if (!entry.releases.length) entry.state = "loading";
    getDiscography(id).then((items) => {
        const releases = items.map(releaseFromApi);
        const savedAt = new Date().toISOString();
        Object.assign(entry, { state: "ok", releases, savedAt, error: "", loading: false, failedAt: 0 });
        saveDiscography(id, releases, savedAt);
    }).catch((err) => {
        // With a saved copy, keep showing it; otherwise explain
        Object.assign(entry, { state: entry.releases.length ? "ok" : "error", error: err.message, loading: false, failedAt: Date.now() });
    }).finally(() => {
        // Redraw where this discography is shown: its artist page, or the Recuperando list (progress)
        const view = currentView().key;
        if (view === "recuperando" || (view === "artista" && decodeURIComponent(route().path.slice("/artista/".length)) === id)) render();
    });
    return entry;
}

function viewOf(a) {
    return discographyView.get(a.id) || { kind: "", oldestFirst: a.lista === "recuperando" };
}

function discographySection(a) {
    const entry = ensureDiscography(a.id);
    const id = esc(a.id);
    let body;
    if (entry.state === "loading" || entry.state === "idle") {
        body = pageStatus({ title: "Carico la discografia", detail: "La chiedo a Deezer.", disc: "spin" });
    } else if (entry.state === "error") {
        body = `<div class="card" style="border-color:#5a2a26"><p class="row"><span class="error">${icon("warning", 20)}</span><b>Discografia non caricata</b></p>
            <p class="muted">Deezer non risponde. Riprova tra qualche minuto.</p>
            <button class="btn small" data-action="disco-reload" data-id="${id}">${icon("retry")}Riprova</button></div>`;
    } else {
        const all = groupReleases(entry.releases, a.nome);
        const groups = visibleGroups(all, a.fatte);
        const hidden = hiddenGroups(all, a.fatte);
        const counts = countKinds(groups);
        const view = viewOf(a);
        const kind = counts[view.kind] ? view.kind : "";
        const chip = (key, label, n) => `<button class="pill${key ? ` kind-${key}` : ""}" data-action="disco-kind" data-id="${id}" data-kind="${key}"
            aria-pressed="${kind === key}">${kind === key ? icon("check", 14) : ""}${esc(label)} ${n}</button>`;
        const chips = [chip("", "Tutte", groups.length),
            ...Object.entries(KINDS).filter(([key]) => counts[key]).map(([key, k]) => chip(key, k.plural, counts[key]))].join("");
        const order = (oldest, label) => `<button data-action="disco-order" data-id="${id}" data-oldest="${oldest}" aria-pressed="${view.oldestFirst === oldest}">${label}</button>`;
        const orders = [order(true, "Dalla più vecchia"), order(false, "Dalla più recente")];
        const queue = a.lista === "recuperando" ? queueOf(all, a.fatte || {}, kindsOf(a)) : null;
        const rows = arrange(groups, kind, view.oldestFirst).map((g) => releaseRow(a, g, queue)).join("");
        const saved = entry.savedAt ? `Aggiornata ${isoDay(new Date(entry.savedAt)) === todayIso() ? "" : "il "}${esc(dateTime(new Date(entry.savedAt)))}` : "";
        body = `<div class="disco-tools stack"><div class="pills" role="group" aria-label="Tipo di uscita">${chips}</div>
            <div class="segments" role="group" aria-label="Ordine">${(a.lista === "recuperando" ? orders : orders.reverse()).join("")}</div></div>
            <p class="faint">${saved}${entry.error ? ` · <span class="warn">Deezer non risponde: è la copia salvata</span>` : ""}</p>
            ${rows ? `<div class="releases">${rows}</div>` : `<p class="muted">Nessuna uscita su Deezer.</p>`}
            ${hidden.length ? fold(`nascoste-${a.id}`, "after-line", `Nascoste perché non sue: ${hidden.length}`, `<ul class="hidden-list">${hidden.map((g) =>
                `<li><span>${esc(g.main.title)}<small>${esc(shortDate(g.date))}</small></span>
                <button class="btn small" data-action="bm-unmark" data-id="${id}" data-key="${esc(g.key)}" aria-label="Rimetti ${esc(g.main.title)}">Rimetti</button></li>`).join("")}</ul>`) : ""}`;
    }
    return `<h2>Discografia</h2>${body}`;
}

function releaseRow(a, g, queue = null) {
    const r = g.main;
    const state = queue?.all.includes(g) ? marksOf(a)[g.key]?.s || "" : null; // null: not in the queue
    const data = `data-id="${esc(a.id)}" data-key="${esc(g.key)}"`;
    const done = state === SKIPPED ? ["skipped", "skip", "Saltato"] : state ? ["listened", "check", "Ascoltato"] : null;
    const versions = g.versions.length
        ? fold(`versioni-${a.id}-${g.key}`, "versions", `+${plural(g.versions.length, "versione", "versioni")}`, `<ul>${g.versions.map((v) =>
            `<li><span>${esc(v.title)}<small>${esc(shortDate(v.date))}</small></span>${safeUrl(v.link)
                ? `<a href="${esc(v.link)}" target="_blank" rel="noopener" aria-label="Apri ${esc(v.title)} su Deezer">${icon("external")}</a>` : ""}</li>`).join("")}</ul>`)
        : "";
    return `<div class="release${done ? ` ${done[0]}` : ""}${queue?.next === g ? " next" : ""}">${cover(r.cover, g.kind)}
        <div class="grow"><p class="title">${esc(r.title)}</p>
            <p class="meta">${kindTag(g.kind)}${esc(a.lista === "recuperando" ? yearOf(g.date) : shortDate(g.date))}${r.explicit ? " · E" : ""}</p></div>
        ${done ? `<span class="state" role="img" aria-label="${done[2]}">${icon(done[1])}</span>` : ""}
        ${state === "" ? `<button class="btn small quiet only-pc" data-action="bm-upto" ${data}>Arrivato qui</button>` : ""}
        <button class="btn small dots" data-action="release-menu" ${data} aria-haspopup="dialog" aria-label="Opzioni di ${esc(r.title)}">${icon("more", 20)}</button>${versions}</div>`;
}

const releaseOf = (a, key) => groupReleases(ensureDiscography(a.id).releases, a.nome).find((g) => g.key === key);

/** The menu "⋯" of a release: the same choices as the Android app. */
function releaseMenu(button) {
    const a = savedArtist(button.dataset.id);
    const g = a && releaseOf(a, button.dataset.key);
    if (!g) return;
    const { queue } = a.lista === "recuperando" ? artistQueue(a) : { queue: null };
    const state = queue?.all.some((x) => x.key === g.key) ? marksOf(a)[g.key]?.s || "" : null;
    const data = `data-id="${esc(a.id)}" data-key="${esc(g.key)}"`;
    const option = (action, glyph, label, note = "", cls = "") =>
        `<button class="${cls}" data-action="${action}" ${data}>${icon(glyph, 20)}<span>${label}${note ? `<small>${note}</small>` : ""}</span></button>`;
    const open = (label, url, cls) => (safeUrl(url)
        ? `<a class="${cls}" href="${esc(url)}" target="_blank" rel="noopener">${icon("external", 20)}<span>${label}</span></a>` : "");
    let first = "";
    if (state === "") first = option("bm-listened", "check", "Ascoltato", "Segna solo questa") + option("bm-upto", "upto", "Arrivato qui", "Segna tutto fino a questa");
    else if (state) first = option("bm-unmark", "undo", state === SKIPPED ? "Annulla salto" : "Annulla ascolto");
    sheet(`<div class="row">${cover(g.main.cover, g.kind, "mid")}<div class="grow"><h2 id="dialog-title">${esc(g.main.title)}</h2>
        <p class="meta">${kindTag(g.kind)}${esc(shortDate(g.date))}</p></div></div>`,
    first + open("Apri su Spotify", spotifySearchUrl(a.nome, g.main.title), first ? "line" : "") + open("Apri su Deezer", g.main.link, "")
        + option("bm-notmine", "hidden", "Non è suo", "L’ha fatta un omonimo: la nascondo", "red line"));
}

function discographyAction(button) {
    const a = savedArtist(button.dataset.id);
    if (!a) return;
    const view = { ...viewOf(a) };
    if (button.dataset.action === "disco-kind") view.kind = button.dataset.kind;
    if (button.dataset.action === "disco-order") view.oldestFirst = button.dataset.oldest === "true";
    if (button.dataset.action === "disco-reload") {
        ensureDiscography(a.id, true);
    }
    discographyView.set(a.id, view);
    render();
}

// ------------------------------------------------------------------ bookmark (Recuperando)

/** The kinds this artist's catch-up includes (saved per artist; compilations are out by default). */
const kindsOf = (a) => (Array.isArray(a.tipi_recupero) && a.tipi_recupero.length ? a.tipi_recupero : DEFAULT_KINDS);

/** The artist's discography as a queue (null while it is not loaded). */
function artistQueue(a) {
    const entry = ensureDiscography(a.id);
    if (entry.state !== "ok") return { entry, queue: null };
    return { entry, queue: queueOf(groupReleases(entry.releases, a.nome), a.fatte || {}, kindsOf(a)) };
}

/** The same queue from the copy saved here, without asking Deezer (Archivio). */
function savedQueue(a) {
    const releases = discographies.get(a.id)?.releases || readSavedDiscography(a.id)?.releases;
    return { queue: releases?.length ? queueOf(groupReleases(releases, a.nome), a.fatte || {}, kindsOf(a)) : null };
}

/** The pills of the kinds, for what to catch up and for the alerts. */
const kindPills = (a, action, chosen) => Object.entries(KINDS).map(([key, k]) =>
    `<button class="pill kind-${key}" data-action="${action}" data-id="${esc(a.id)}" data-kind="${key}" aria-pressed="${chosen.includes(key)}">
        ${chosen.includes(key) ? icon("check", 14) : ""}${esc(k.label)}</button>`).join("");

function bookmarkSection(a) {
    const { entry, queue } = artistQueue(a);
    const id = esc(a.id);
    const undo = Object.values(marksOf(a)).some((m) => m?.s !== NOT_MINE)
        ? `<button class="btn small plain" data-action="bm-undo" data-id="${id}">${icon("undo")}Annulla l’ultimo</button>` : "";
    const p = queue ? progress(queue) : { done: 0, total: 0 };
    const head = `<div class="between"><h2 class="eyebrow green">Segnalibro</h2>${p.total ? `<span class="fraction big">${p.done}<span>/${p.total}</span></span>` : ""}</div>
        ${p.total ? bookmarkBar(p.done, p.total) : ""}`;
    let body;
    if (!queue) {
        body = `<p class="muted">${entry.state === "error" ? "Il segnalibro torna appena Deezer risponde. Quello che hai segnato è salvato." : "Carico la discografia da Deezer…"}</p>`;
    } else if (!queue.total) {
        body = `<p class="muted">Nessuna uscita da recuperare con i tipi scelti qui sotto.</p>${undo}`;
    } else if (queue.finished) {
        body = a.fine_tenuta
            ? `<h2>Discografia finita</h2><p class="muted">Resta in Recuperando: le uscite nuove compariranno qui.</p>${undo}`
            : `<h2>Discografia finita</h2><p class="muted">Hai ascoltato tutte e ${p.total} le uscite scelte. Cosa ne facciamo?</p>
                <button class="btn primary" data-action="bm-end" data-id="${id}" data-choice="controllare">Sposta in Controllare</button>
                <div class="pair"><button class="btn" data-action="bm-end" data-id="${id}" data-choice="tieni">Tieni qui</button>
                <button class="btn" data-action="bm-end" data-id="${id}" data-choice="archivio">Archivia</button></div>${undo}`;
    } else {
        const g = queue.next;
        const data = `data-id="${id}" data-key="${esc(g.key)}"`;
        body = `<div class="next-release">${cover(g.main.cover, g.kind, "big")}<div class="grow"><p class="faint">Prossima da ascoltare</p>
                <h2>${esc(g.main.title)}</h2><p class="meta">${kindTag(g.kind)}${esc(yearOf(g.date))}</p></div></div>
            <div class="pair"><button class="btn primary" data-action="bm-listened" ${data}>${icon("check")}Ascoltato</button>
                <button class="btn" data-action="bm-skip" ${data}>${icon("skip")}Salta</button></div>${undo}`;
    }
    return `<div class="card">${head}${body}</div>
        <div class="card"><h3>Cosa recuperare</h3><div class="pills" role="group" aria-label="Tipi da recuperare">${kindPills(a, "bm-kind", kindsOf(a))}</div>
            <label class="switch"><span>Quando finisco, sposta in Controllare</span>
                <input type="checkbox" role="switch" data-action="bm-auto" data-id="${id}"${a.auto_sposta ? " checked" : ""}></label></div>`;
}

/** Ascoltato, Salta, Annulla, Arrivato qui, tipi, fine della discografia: saved in the artist's document. */
async function bookmarkAction(target) {
    const uid = account.user?.uid;
    const a = savedArtist(target.dataset.id);
    if (!uid || !a) return;
    const { action, key, kind, choice } = target.dataset;
    actionError = "";
    infoMessage = "";
    if (action === "bm-notmine") {
        const title = releaseOf(a, key)?.main.title;
        if (!title || !(await ask({ title: `Nascondere «${title}»?`, confirm: "Nascondi",
            text: "È di un omonimo: non comparirà più nella discografia né nel segnalibro. Puoi rimetterla da «Nascoste perché non sue», in fondo alla discografia." }))) return;
    }
    const current = savedArtist(a.id); // the window may have stayed open for a while
    if (!current || account.user?.uid !== uid) return;
    const fatte = marksByKey(current.fatte || {});
    const fields = {};
    if (action === "bm-listened") fields.fatte = mark(fatte, key, LISTENED);
    else if (action === "bm-skip") fields.fatte = mark(fatte, key, SKIPPED);
    else if (action === "bm-undo") fields.fatte = undoLast(fatte).fatte;
    else if (action === "bm-notmine") fields.fatte = mark(fatte, key, NOT_MINE);
    else if (action === "bm-unmark") fields.fatte = unmark(fatte, key);
    else if (action === "bm-upto") {
        const { queue } = artistQueue(a);
        if (queue) fields.fatte = markUpTo(queue.all, key, fatte);
    } else if (action === "bm-kind") {
        const kinds = kindsOf(a);
        const next = kinds.includes(kind) ? kinds.filter((k) => k !== kind) : [...kinds, kind];
        if (!next.length) return; // at least one kind
        fields.tipi_recupero = next;
    } else if (action === "bm-auto") {
        fields.auto_sposta = target.checked;
    } else if (action === "bm-end") {
        if (choice === "tieni") fields.fine_tenuta = true;
        else {
            fields.lista = choice;
            fields.fine_tenuta = false;
            infoMessage = `${a.nome} è passato in ${LISTS[choice].label}.`;
        }
    }
    if (!Object.keys(fields).length) return;
    // Just finished: with "sposta in automatico" the artist goes to Controllare at once
    if (fields.fatte && a.auto_sposta && a.lista === "recuperando") {
        const { queue } = artistQueue({ ...a, fatte: fields.fatte });
        if (queue?.finished) {
            fields.lista = "controllare";
            infoMessage = `Discografia finita: ${a.nome} è passato in Controllare.`;
        }
    }
    try {
        await updateArtist(uid, a.id, fields, current);
    } catch (err) {
        actionError = explainError(err);
        infoMessage = "";
    }
    render();
}

// ------------------------------------------------------------------ alerts (Controllare)

/** The kinds of release this person is told about for this artist (all, unless changed). */
const alertKindsOf = (a) => (Array.isArray(a.tipi_avviso) && a.tipi_avviso.length ? a.tipi_avviso : Object.keys(KINDS));

function alertsSection(a) {
    return `<div class="card"><h3>Avvisi</h3><p class="muted">Ti arriva una notifica quando ${esc(a.nome)} pubblica un’uscita di questi tipi.</p>
        <div class="pills" role="group" aria-label="Tipi di uscita da segnalare">${kindPills(a, "alert-kind", alertKindsOf(a))}</div></div>`;
}

async function alertAction(button) {
    const uid = account.user?.uid;
    const a = savedArtist(button.dataset.id);
    if (!uid || !a) return;
    const kinds = alertKindsOf(a);
    const kind = button.dataset.kind;
    const next = kinds.includes(kind) ? kinds.filter((k) => k !== kind) : [...kinds, kind];
    if (!next.length) return; // at least one kind: to get none, move the artist to Recuperando or Archivio
    actionError = "";
    try {
        await updateArtist(uid, a.id, { tipi_avviso: next });
    } catch (err) {
        actionError = explainError(err);
        render();
    }
}

// ------------------------------------------------------------------ notifications (Impostazioni)

function ntfyCard() {
    const saved = userSettings.data.ntfy || "";
    const topic = ntfyDraft ?? saved;
    const status = { sending: `<p class="muted">Invio…</p>`, ok: `<p class="ok" role="status">${esc(ntfyTest.message)}</p>`,
        error: `<p class="error" role="alert">${esc(ntfyTest.message)}</p>` }[ntfyTest.state] || "";
    return `<div class="card">
        <p>Dal web arrivano con l’app ntfy. Scegli un argomento difficile da indovinare e usa lo stesso nell’app ntfy.</p>
        <div class="section"><label class="muted" for="ntfy-topic">Argomento ntfy</label>
        <input type="text" id="ntfy-topic" value="${esc(topic)}" placeholder="ad esempio cns-x7Kp2…" autocomplete="off" autocapitalize="off" spellcheck="false" maxlength="64"></div>
        <div class="pair"><button class="btn small primary" data-action="ntfy-save">Salva</button>
            <button class="btn small" data-action="ntfy-test"${TOPIC_PATTERN.test(saved) && topic === saved ? "" : " disabled"}>Manda una prova</button></div>${status}
        <p class="faint">Con l’app Android non serve: le notifiche arrivano direttamente. Di notte, dalle 23 alle 8, arrivano senza suono.</p></div>`;
}

async function ntfyAction(action) {
    const uid = account.user?.uid;
    if (!uid) return;
    const attempt = ntfyTest;
    const box = document.getElementById("ntfy-topic");
    if (action === "ntfy-save") {
        const topic = (ntfyDraft ?? box?.value ?? "").trim().replace(/^https?:\/\/ntfy\.sh\//, "");
        if (topic && !TOPIC_PATTERN.test(topic)) {
            Object.assign(attempt, { state: "error", message: "Solo lettere, cifre, - e _ (massimo 64)." });
            render();
            return;
        }
        try {
            await saveSettings(uid, { ntfy: topic });
            if (attempt !== ntfyTest) return;
            ntfyDraft = null;
            Object.assign(attempt,{ state: "ok", message: topic ? "Salvato ✓" : "Argomento tolto: le uscite nuove resteranno solo in Novità." });
        } catch (err) {
            Object.assign(attempt, { state: "error", message: explainError(err) });
        }
        box?.blur();
        render();
        return;
    }
    // "Manda una prova": straight from the phone to ntfy, as GitHub will do
    Object.assign(attempt, { state: "sending", message: "" });
    render();
    try {
        const resp = await fetch("https://ntfy.sh/", {
            method: "POST",
            body: JSON.stringify({
                topic: userSettings.data.ntfy, title: "CNS", tags: ["headphones"],
                message: "Le notifiche funzionano: ti scrivo quando un artista di Controllare pubblica qualcosa.",
            }),
        });
        if (!resp.ok) throw new Error(`ntfy ha risposto ${resp.status}`);
        Object.assign(attempt, { state: "ok", message: "Prova inviata: controlla il telefono ✓" });
    } catch (err) {
        Object.assign(attempt, { state: "error", message: `Prova non inviata: ${err.message}` });
    }
    render();
}

async function clearNovita() {
    const uid = account.user?.uid;
    if (!uid || !novita.list.length) return;
    const ids = novita.list.map((n) => n.id); // only the ones counted in the window
    if (!(await ask({ title: "Svuotare le Novità?", confirm: "Svuota", danger: true,
        text: ids.length === 1 ? "Cancello l’unica uscita nuova, anche nell’app Android. Resta nella discografia dell’artista."
            : `Cancello tutte le ${ids.length} uscite nuove, anche nell’app Android. Restano nelle discografie degli artisti.` }))) return;
    if (account.user?.uid !== uid) return;
    try {
        await removeNovita(uid, ids);
    } catch (err) {
        novita.error = explainError(err);
        render();
    }
}

// ------------------------------------------------------------------ account (Impostazioni)

// ------------------------------------------------------------------ backup (Impostazioni)

function backupCard() {
    const status = backupStatus.message
        ? `<p class="${backupStatus.ok ? "notice" : "error"}" role="status">${esc(backupStatus.message)}</p>` : "";
    return `<div class="card"><p>Un file con liste, note, segnalibri, canzoni spuntate e avvisi. Vale anche per l’app Android.</p>
        <div class="pair"><button class="btn small primary" data-action="backup-download"${artists.state === "ok" ? "" : " disabled"}>Scarica la copia</button>
            <button class="btn small" data-action="backup-choose">Ripristina</button></div>
        <input type="file" id="backup-file" accept="application/json,.json" aria-label="File della copia" hidden>${status}</div>`;
}

function downloadBackup() {
    const backup = buildBackup({
        artists: artists.list, settings: userSettings.data, novita: novita.list, anteprime: anteprime.list,
        email: account.user?.email || "",
    });
    const url = URL.createObjectURL(new Blob([JSON.stringify(backup, null, 1)], { type: "application/json" }));
    const link = Object.assign(document.createElement("a"), { href: url, download: backupFileName() });
    document.body.appendChild(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
    Object.assign(backupStatus, { ok: true, message: `Copia salvata: ${plural(artists.list.length, "artista", "artisti")}` });
    render();
}

async function restoreBackup(input) {
    const uid = account.user?.uid;
    const file = input.files?.[0];
    input.value = ""; // the same file can be chosen again
    if (!uid || !file) return;
    try {
        const backup = parseBackup(await file.text());
        const skipped = backup.skipped ? ` ${plural(backup.skipped, "non è valido e lo salto", "non sono validi e li salto")}.` : "";
        const day = dayOf(backup.saved);
        if (!(await ask({ title: "Ripristinare la copia?", confirm: "Ripristina",
            text: `Ripristino ${plural(backup.artists.length, "artista", "artisti")} dalla copia${day ? ` ${day}` : ""}.${skipped} Quelli con lo stesso codice vengono sostituiti, gli altri restano.` }))) return;
        if (account.user?.uid !== uid) return;
        await restoreArtists(uid, backup.artists);
        if (backup.ntfy) await saveSettings(uid, { ntfy: backup.ntfy });
        Object.assign(backupStatus, { ok: true, message: `Copia ripristinata: ${plural(backup.artists.length, "artista", "artisti")}` });
    } catch (err) {
        Object.assign(backupStatus, { ok: false, message: `Copia non ripristinata: ${err.code ? explainError(err) : err.message}.` });
    }
    render();
}

function pageImpostazioni() {
    const section = (title, body) => `<section class="section"><h2 class="eyebrow">${title}</h2>${body}</section>`;
    const install = installPrompt
        ? `<p class="muted">Aggiungila alla schermata Home per aprirla come un’app.</p>
            <button class="btn small" data-action="install">${icon("add")}Aggiungi alla schermata Home</button>` : "";
    const app = `<div class="card"><div class="between"><b>CNS sul web</b><a class="link" href="privacy.html">Privacy</a></div>${install}
        <p class="faint">${esc(buildLabel())}. Uscite, copertine e foto da Deezer; uscite annunciate da iTunes.</p></div>`;
    // On the PC two columns: the account and the app on the left, notifications and backup on the right
    return header("Impostazioni", "Account, notifiche e copia di sicurezza.") + notices()
        + `<div class="settings main"><div class="stack">${section("Account", accountCard())}${section("App", app)}</div>
        <div class="stack">${section("Notifiche", ntfyCard())}${notAllowed() ? "" : section("Copia di sicurezza", backupCard())}</div></div>`;
}

function accountCard() {
    const u = account.user;
    const disabled = account.busy ? " disabled" : "";
    const code = u.uid.length > 9 ? `${u.uid.slice(0, 4)}…${u.uid.slice(-4)}` : u.uid;
    return `<div class="card"><div class="row">${photo("", u.name || u.email, "account")}<div class="grow"><b>${esc(u.name || u.email)}</b>
            <p class="muted" style="overflow-wrap:anywhere">${u.name && u.email ? `${esc(u.email)} · Google` : "Accesso con Google"}</p></div></div>
        <div class="uid">Codice utente <code>${esc(code)}</code>
            <button class="btn small" data-action="copy-uid">${icon(copied ? "check" : "copy", 16)}${copied ? "Copiato" : "Copia"}</button></div>
        ${account.error ? `<p class="error" role="alert">${esc(account.error)}</p>` : ""}
        <div class="pair"><button class="btn small" data-action="sign-out"${disabled}>Esci</button>
            <button class="btn small outline" data-action="delete-account"${disabled}>Elimina l’account</button></div></div>`;
}

// ------------------------------------------------------------------ Firebase

/** Follow what belongs to the signed-in account (its artists, GitHub's status); stop when signing out. */
function followAccount() {
    stopWatching.forEach((stop) => stop());
    stopWatching = [];
    const uid = account.user?.uid;
    if (uid !== ntfyTest.uid) {
        ntfyDraft = null;
        ntfyTest = { uid, state: "", message: "" };
        const box = document.getElementById("ntfy-topic");
        if (box) {
            box.value = "";
            box.blur(); // render normally keeps a focused input in place
        }
    }
    const session = ntfyTest;
    github = { state: uid ? "loading" : "idle", data: null, error: "" };
    artists = { state: uid ? "loading" : "idle", list: [], error: "" };
    userSettings = { state: uid ? "loading" : "idle", data: {}, error: "" };
    novita = { state: uid ? "loading" : "idle", list: [], error: "" };
    anteprime = { state: uid ? "loading" : "idle", list: [], error: "" };
    if (!uid) return;
    stopWatching.push(watchDocument(`utenti/${uid}`,
        (data) => {
            if (session !== ntfyTest) return;
            userSettings = { state: "ok", data: data || {}, error: "" };
            // The old versions saved the e-mail here, for the list of invited people: not needed any more
            if ("email" in userSettings.data) forgetEmail(uid).catch(() => { /* next time */ });
            render();
        },
        (err) => { if (session !== ntfyTest) return; userSettings = { state: "error", data: {}, error: explainError(err) }; render(); }));
    stopWatching.push(watchAnteprime(uid,
        (list) => { anteprime = { state: "ok", list, error: "" }; render(); },
        (err) => { anteprime = { state: "error", list: [], error: explainError(err) }; render(); }));
    stopWatching.push(watchNovita(uid,
        (list) => { novita = { state: "ok", list, error: "" }; if (currentView().key === "novita") markNovitaSeen(); render(); },
        (err) => { novita = { state: "error", list: [], error: explainError(err) }; render(); }));
    stopWatching.push(watchDocument("stato/github",
        (data) => { github = { state: "ok", data, error: "" }; render(); },
        (err) => { github = { state: "error", data: null, error: explainError(err) }; render(); }));
    stopWatching.push(watchArtists(uid,
        (list) => { artists = { state: "ok", list, error: "" }; render(); },
        (err) => { artists = { state: "error", list: [], error: explainError(err), code: err?.code || "" }; render(); }));
}

async function accountAction(action) {
    account.error = "";
    account.done = "";
    if (action === "copy-uid") {
        try {
            await navigator.clipboard.writeText(account.user.uid);
            copied = true;
            setTimeout(() => { copied = false; render(); }, 2000);
        } catch {
            account.error = `Non riesco a copiare. Il codice è ${account.user.uid}`;
        }
        render();
        return;
    }
    if (action === "delete-account" && !(await ask({ title: "Eliminare l’account?", confirm: "Elimina", danger: true, glyph: "remove",
        text: "Cancello da Firebase i tuoi artisti con note e segnalibri, le Novità, le uscite in arrivo, i telefoni per le notifiche e l’account, anche per l’app Android. Per sicurezza Google ti chiede di confermare chi sei.",
        warning: "Non si può annullare: prima, se vuoi, scarica la copia di sicurezza." }))) return;
    if (action === "sign-out" && !(await ask({ title: "Uscire dall’account?", confirm: "Esci",
        text: "I tuoi artisti restano salvati nell’account: li ritrovi quando rientri." }))) return;
    account.busy = true;
    let deleted = false;
    render();
    try {
        if (action === "delete-account") {
            stopWatching.forEach((stop) => stop()); // no more listening to what is being deleted
            stopWatching = [];
            await deleteAccount();
            deleted = true;
        } else {
            await (action === "sign-in" ? signIn() : signOutUser());
        }
    } catch (err) {
        if (action === "delete-account" && account.user) followAccount(); // nothing (or not all) deleted: listen again
        account.error = explainError(err);
    }
    account.busy = false;
    if (deleted) account.done = "Account eliminato.";
    render();
}

/** Add, move or remove an artist. Firestore keeps the change on the phone if offline and sends it later. */
async function artistAction(button) {
    const { action, id, lista } = button.dataset;
    const uid = account.user?.uid;
    if (!uid) return;
    actionError = "";
    try {
        if (action === "add") {
            const found = search.results.find((a) => a.id === id);
            if (savedArtist(id)) await updateArtist(uid, id, { lista });
            else if (found) await addArtist(uid, found, lista);
        } else if (action === "move") {
            await updateArtist(uid, id, { lista });
        } else if (action === "remove") {
            const a = savedArtist(id);
            if (!(await ask({ title: `Togliere ${a?.nome || "questo artista"}?`, confirm: "Togli", danger: true,
                text: "Perdi la nota e il segnalibro di questo artista, anche nell’app Android." }))) return;
            if (account.user?.uid !== uid) return;
            const back = LISTS[a?.lista]?.path || "/";
            await removeArtist(uid, id);
            location.hash = `#${back}`;
        }
    } catch (err) {
        actionError = explainError(err);
        render();
    }
}

async function saveNote(textarea) {
    const uid = account.user?.uid;
    const a = savedArtist(textarea.dataset.id);
    const nota = textarea.value.trim().slice(0, 500);
    if (!uid || !a || (a.nota || "") === nota) return;
    try {
        await updateArtist(uid, a.id, { nota });
    } catch (err) {
        actionError = explainError(err);
        render();
    }
}

// ------------------------------------------------------------------ rendering

function render() {
    const view = currentView();
    const app = document.getElementById("app");
    const typing = document.activeElement;
    if (typing?.id === "search" && view.key === "cerca" && app.querySelector("#results")) {
        // Typing a search: redraw only the results, so the box keeps the focus and the keyboard
        app.querySelector("#results").innerHTML = searchResults(route().params.get("lista") === "recuperando" ? "recuperando" : "controllare");
    } else if (("nota" in (typing?.dataset || {}) && view.key === "artista") || (typing?.id === "ntfy-topic" && view.key === "impostazioni")) {
        // Writing in a box: leave the page as it is until the box is left
    } else {
        app.innerHTML = account.user ? view.render() : pageWelcome();
        if (swipeDirection) {
            app.classList.remove("swipe-next", "swipe-prev");
            void app.offsetWidth; // restart the animation
            app.classList.add(`swipe-${swipeDirection}`);
            swipeDirection = "";
        }
    }
    document.title = `${view.label} – CNS`;
    const sub = Boolean(account.user) && ["cerca", "artista"].includes(view.key);
    document.body.classList.toggle("sub", sub);
    document.getElementById("sub-bar").innerHTML = sub ? `<a href="#${LISTS[view.tab].path}" aria-label="Indietro">${icon("back", 24)}</a>
        <span>${view.key === "cerca" ? `Aggiungi a ${LISTS[view.tab].label}` : ""}</span>` : "";
    renderNav(view.tab);
}

function renderNav(active) {
    if (active === "novita") markNovitaSeen();
    const counts = account.user
        ? { controllare: inList("controllare").length, recuperando: inList("recuperando").length, novita: unseenNovita() }
        : {};
    const nav = document.getElementById("nav-links");
    nav.hidden = !account.user;
    nav.innerHTML = PAGES.map((p) => {
        const n = counts[p.key];
        return `<a href="#${p.path}" class="${active === p.key ? "active" : ""}"${active === p.key ? ' aria-current="page"' : ""}>${icon(p.key, 22)}${esc(p.label)}${n ? ` <span class="count${p.key === "novita" ? " new" : ""}">${n}</span>` : ""}</a>`;
    }).join("");
}

// ------------------------------------------------------------------ events

window.addEventListener("hashchange", () => {
    actionError = "";
    infoMessage = "";
    const { path, params } = route();
    if (path === "/cerca" && params.get("q") === null && document.activeElement?.id !== "search") {
        // A new search starts empty
        Object.assign(search, { query: "", state: "idle", results: [], error: "" });
    }
    render();
    window.scrollTo(0, 0);
    if (path === "/cerca") document.getElementById("search")?.focus();
});

document.addEventListener("click", (e) => {
    const button = e.target.closest("[data-action]");
    if (!button) return;
    const action = button.dataset.action;
    if (["sign-in", "sign-out", "copy-uid", "delete-account"].includes(action)) accountAction(action);
    if (["add", "move", "remove"].includes(action)) artistAction(button);
    if (["disco-kind", "disco-order", "disco-reload"].includes(action)) discographyAction(button);
    if (action.startsWith("bm-") && action !== "bm-auto") bookmarkAction(button);
    if (action === "alert-kind") alertAction(button);
    if (action === "ntfy-save" || action === "ntfy-test") ntfyAction(action);
    if (action === "backup-download") downloadBackup();
    if (action === "backup-choose") document.getElementById("backup-file")?.click();
    if (action === "release-menu") releaseMenu(button);
    if (action === "reload") location.reload();
    if (action === "novita-clear") clearNovita();
    if (action === "install" && installPrompt) {
        installPrompt.prompt();
        installPrompt.userChoice.finally(() => { installPrompt = null; render(); });
    }
});

document.addEventListener("input", (e) => {
    if (e.target.id === "ntfy-topic") ntfyDraft = e.target.value;
    if (e.target.id !== "search") return;
    search.query = e.target.value;
    scheduleSearch();
});

document.addEventListener("change", (e) => {
    if ("nota" in e.target.dataset) saveNote(e.target);
    if (e.target.dataset.action === "bm-auto") bookmarkAction(e.target);
    if (e.target.id === "backup-file") restoreBackup(e.target);
});

document.addEventListener("focusout", (e) => {
    // After leaving the note box, draw the page again with what was saved
    if ("nota" in e.target.dataset || e.target.id === "ntfy-topic") setTimeout(render, 0);
});

document.addEventListener("toggle", (e) => {
    const key = e.target.dataset?.fold;
    if (key) openDetails[e.target.open ? "add" : "delete"](key);
}, true);

window.addEventListener("beforeinstallprompt", (e) => {
    e.preventDefault(); // shown as a button in Impostazioni instead of Chrome's banner
    installPrompt = e;
    if (currentView().key === "impostazioni") render();
});

// ------------------------------------------------------------------ swipe between pages

let swipe = null; // the touch in progress: {x, y, horizontal}

/** The menu page a swipe leads to (step +1 = next, -1 = previous), or null at the ends and off the menu. */
function swipeTarget(step) {
    const index = PAGES.findIndex((p) => p.path === route().path || (p.path === "/" && route().path === ""));
    const target = index === -1 ? null : PAGES[index + step];
    return target ? `#${target.path}` : null;
}

function endSwipe() {
    swipe = null;
    const app = document.getElementById("app");
    app.style.transition = "";
    app.style.transform = "";
}

document.addEventListener("touchstart", (e) => {
    swipe = null;
    if (e.touches.length !== 1) return;
    const t = e.touches[0];
    if (t.clientX < SWIPE_EDGE || t.clientX > window.innerWidth - SWIPE_EDGE) return;
    if (e.target.closest(".nav-links, .segments, dialog, input, select, textarea")) return; // they scroll or type by themselves
    swipe = { x: t.clientX, y: t.clientY, horizontal: null };
}, { passive: true });

document.addEventListener("touchmove", (e) => {
    if (!swipe) return;
    const dx = e.touches[0].clientX - swipe.x;
    const dy = e.touches[0].clientY - swipe.y;
    // Decide once, after a few px: sideways = swipe, otherwise the page is just scrolling
    if (swipe.horizontal === null && Math.hypot(dx, dy) > 12) swipe.horizontal = Math.abs(dx) > Math.abs(dy) * 1.5;
    if (swipe.horizontal && swipeTarget(dx < 0 ? 1 : -1)) {
        const app = document.getElementById("app");
        app.style.transition = "none";
        app.style.transform = `translateX(${dx / 4}px)`; // the page follows the finger a little
    }
}, { passive: true });

document.addEventListener("touchend", (e) => {
    if (!swipe) return;
    const dx = e.changedTouches[0].clientX - swipe.x;
    const horizontal = swipe.horizontal;
    endSwipe();
    if (!horizontal || Math.abs(dx) < SWIPE_MIN) return;
    const step = dx < 0 ? 1 : -1; // finger to the left: next page
    const target = swipeTarget(step);
    if (!target) return;
    swipeDirection = step > 0 ? "next" : "prev";
    location.hash = target;
});
document.addEventListener("touchcancel", endSwipe);

// On the PC the arrow keys do what the swipe does on the phone (not while typing in a box)
document.addEventListener("keydown", (e) => {
    if (e.altKey || e.ctrlKey || e.metaKey || e.shiftKey) return;
    if (e.target.closest("input, textarea, select, dialog, [contenteditable]")) return;
    const step = e.key === "ArrowRight" ? 1 : e.key === "ArrowLeft" ? -1 : 0;
    const target = step && swipeTarget(step);
    if (!target) return;
    e.preventDefault();
    swipeDirection = step > 0 ? "next" : "prev";
    location.hash = target;
});
// The slide-in class goes away once played, so a later redraw never starts from an old animation
document.getElementById("app").addEventListener("animationend", (e) => e.currentTarget.classList.remove("swipe-next", "swipe-prev"));

// ------------------------------------------------------------------ start

render();

startFirebase((user) => {
    account.state = "ready";
    account.user = user;
    followAccount();
    render();
}).catch(() => {
    account.state = "unavailable";
    render();
});

if ("serviceWorker" in navigator) {
    navigator.serviceWorker.register("sw.js").catch(() => { /* works without, just not offline */ });
}
