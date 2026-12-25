// The discography in the artist page: the copy on the phone, Deezer, the rows and the menu of a release.
import { getDiscography, safeUrl } from "./deezer.js";
import { MAX_VOTE, notesOf, voteOf } from "./ascolto.js";
import { arrange, countKinds, groupReleases, KINDS, releaseFromApi, spotifySearchUrl } from "./discografia.js";
import { hiddenGroups, LISTENED, queueOf, SKIPPED, visibleGroups } from "./segnalibro.js";
import { cover, esc, icon, kindTag, pageStatus, sheet, shortDate, yearOf } from "./ui.js";
import { discographies, discographyView } from "./stato.js";
import { dateTime, fold, isoDay, plural, savedArtist, todayIso } from "./comuni.js";
import { currentView, render, shownArtist } from "./naviga.js";
import { artistQueue, kindsOf, marksOf } from "./recupero.js";

const DISCOGRAPHY_FRESH_HOURS = 6; // a discography saved on the phone is asked again to Deezer after this
const cacheKey = (id) => `cns.discografia.${id}`;

export function readSavedDiscography(id) {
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
export function ensureDiscography(id, force = false) {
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
        if (currentView().key === "recuperando" || shownArtist() === id) render();
    });
    return entry;
}

function viewOf(a) {
    return discographyView.get(a.id) || { kind: "", oldestFirst: a.lista === "recuperando" };
}

export function discographySection(a) {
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
            <p class="meta">${kindTag(g.kind)}${esc(a.lista === "recuperando" ? yearOf(g.date) : shortDate(g.date))}${voteOf(a, g.key).vote ? ` · Voto ${voteOf(a, g.key).vote}` : ""}${r.explicit ? " · E" : ""}</p></div>
        ${done ? `<span class="state" role="img" aria-label="${done[2]}">${icon(done[1])}</span>` : ""}
        ${state === "" ? `<button class="btn small quiet only-pc" data-action="bm-upto" ${data}>Arrivato qui</button>` : ""}
        <button class="btn small dots" data-action="release-menu" ${data} aria-haspopup="dialog" aria-label="Opzioni di ${esc(r.title)}">${icon("more", 20)}</button>${versions}</div>`;
}

export const releaseOf = (a, key) => groupReleases(ensureDiscography(a.id).releases, a.nome).find((g) => g.key === key);

/** The menu "⋯" of a release: the same choices as the Android app. */
export function releaseMenu(button) {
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
    const there = Object.hasOwn(notesOf(a.ascoltare), g.key);
    const { vote, note } = voteOf(a, g.key);
    let first = "";
    if (state === "") first = option("bm-listened", "check", "Ascoltato", "Segna solo questa") + option("bm-upto", "upto", "Arrivato qui", "Segna tutto fino a questa");
    else if (state) first = option("bm-unmark", "undo", state === SKIPPED ? "Annulla salto" : "Annulla ascolto");
    sheet(`<div class="row">${cover(g.main.cover, g.kind, "mid")}<div class="grow"><h2 id="dialog-title">${esc(g.main.title)}</h2>
        <p class="meta">${kindTag(g.kind)}${esc(shortDate(g.date))}</p></div></div>`,
    first + (marksOf(a)[g.key]?.s !== LISTENED
        ? option("later-toggle", there ? "remove" : "recuperando", there ? "Togli da «Da ascoltare»" : "Ascolta più tardi", there ? "" : "La metto in «Da ascoltare»", first ? "line" : "") : "")
        + option("later-vote", "edit", "Voto e nota", esc([vote && `${vote} su ${MAX_VOTE}`, note].filter(Boolean).join(" · ")))
        + open("Apri su Spotify", spotifySearchUrl(a.nome, g.main.title), "line") + open("Apri su Deezer", g.main.link, "")
        + option("bm-notmine", "hidden", "Non è suo", "L’ha fatta un omonimo: la nascondo", "red line"));
}

export function discographyAction(button) {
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
