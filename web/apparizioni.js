// The section "Compare in" of the artist page (its rules are in compare.js).
import { explainError, readCompareIn, updateArtist } from "./firebase.js";
import { safeUrl } from "./deezer.js";
import { spotifySearchUrl } from "./discografia.js";
import { choose, forget, MINE, NOT_MINE, songsOf, splitSongs, toggleHeard } from "./compare.js";
import { cover, esc, icon, sheet, shortDate, yearOf } from "./ui.js";
import { account, shared } from "./stato.js";
import { fold, plural, savedArtist } from "./comuni.js";
import { currentView, render, route } from "./naviga.js";

const FIRST = 8; // songs in view, the others under "Mostra le altre"
const FRESH_MS = 30 * 60 * 1000; // GitHub writes once a night
const entries = new Map(); // artist id -> { state: "loading" | "ok" | "error", songs, searched, at }

function ensureCompareIn(id, force = false) {
    const old = entries.get(id);
    if (old && !force && (old.state === "loading" || Date.now() - old.at < FRESH_MS)) return old;
    const entry = { state: old?.state === "ok" ? "ok" : "loading", songs: old?.songs || [], searched: old?.searched || false, at: Date.now() };
    entries.set(id, entry);
    readCompareIn(id).then((data) => {
        Object.assign(entry, { state: "ok", songs: songsOf(data), searched: Boolean(data) });
    }).catch(() => {
        if (entry.state !== "ok") entry.state = "error";
    }).finally(() => {
        if (currentView().key === "artista" && decodeURIComponent(route().path.slice("/artista/".length)) === id) render();
    });
    return entry;
}

const choicesOf = (a) => (a.compare && typeof a.compare === "object" ? a.compare : {});
const attrs = (a, key) => `data-id="${esc(a.id)}" data-key="${esc(key)}"`;

export function compareSection(a) {
    const entry = ensureCompareIn(a.id);
    let body;
    if (entry.state === "loading") body = `<p class="muted" role="status">Carico le canzoni.</p>`;
    else if (entry.state === "error") {
        body = `<p class="muted">Le canzoni non si sono caricate.</p>
            <button class="btn small" data-action="compare-reload" data-id="${esc(a.id)}">${icon("retry")}Riprova</button>`;
    } else if (!entry.searched) body = `<p class="muted">Non ancora cercate: la ricerca gira di notte, qualche artista alla volta.</p>`;
    else if (!entry.songs.length) body = `<p class="muted">Nessuna canzone trovata sui dischi di altri.</p>`;
    else body = lists(a, splitSongs(entry.songs, choicesOf(a)));
    return `<div class="section compare"><h2>Compare in</h2>${body}</div>`;
}

function lists(a, { shown, hidden, toConfirm, heard }) {
    const rows = (songs) => `<div class="releases">${songs.map((s) => songRow(a, s)).join("")}</div>`;
    const rest = shown.slice(FIRST);
    return `<p class="muted">Canzoni di ${esc(a.nome)} sui dischi di altri${shown.length ? `: ${heard} di ${shown.length} ascoltate` : ""}.</p>
        ${toConfirm.length ? fold(`compare-conferma-${a.id}`, "to-confirm", `Da confermare: ${plural(toConfirm.length, "disco", "dischi")}`,
        `<p class="muted">Trovati per nome: potrebbero essere di un omonimo.</p>${toConfirm.map((r) => recordCard(a, r)).join("")}`) : ""}
        ${shown.length ? rows(shown.slice(0, FIRST)) : ""}
        ${rest.length ? fold(`compare-altre-${a.id}`, "after-line", `Mostra le altre ${rest.length}`, rows(rest)) : ""}
        ${hidden.length ? fold(`compare-nascoste-${a.id}`, "after-line", `Nascoste perché non sue: ${hidden.length}`, `<ul class="hidden-list">${hidden.map((s) =>
        `<li><span>${esc(s.title)}<small>${esc(byline(s))}</small></span>
            <button class="btn small" data-action="compare-back" ${attrs(a, s.key)} aria-label="Rimetti ${esc(s.title)}">Rimetti</button></li>`).join("")}</ul>`) : ""}`;
}

/** "Artista · Disco · 2019"; the record is left out when it has the name of the song. */
const byline = (s) => [s.artists[0], s.record === s.title ? "" : s.record, s.date && yearOf(s.date)].filter(Boolean).join(" · ");

function songRow(a, s) {
    return `<div class="release">${cover(s.cover, "featuring")}
        <div class="grow"><p class="title">${esc(s.title)}</p><p class="meta">${esc(byline(s))}</p></div>
        <button class="btn small dots tick" data-action="compare-heard" ${attrs(a, s.key)} aria-pressed="${s.heard}" aria-label="Ascoltata: ${esc(s.title)}">${icon("check", 20)}</button>
        <button class="btn small dots" data-action="compare-menu" ${attrs(a, s.key)} aria-haspopup="dialog" aria-label="Opzioni di ${esc(s.title)}">${icon("more", 20)}</button></div>`;
}

function recordCard(a, r) {
    const link = r.songs.find((s) => safeUrl(s.link))?.link;
    return `<div class="card"><div class="row">${cover(r.cover, "featuring")}<div class="grow"><p class="title">${esc(r.title)}</p>
        <p class="meta">${esc([r.artists[0], r.date && yearOf(r.date)].filter(Boolean).join(" · "))}</p></div>
        ${link ? `<a class="btn small dots" href="${esc(link)}" target="_blank" rel="noopener" aria-label="Ascolta ${esc(r.title)} su Deezer">${icon("external", 20)}</a>` : ""}</div>
        <p class="muted">${esc(r.songs.map((s) => s.title).join(", "))}</p>
        <div class="pair"><button class="btn small" data-action="compare-mine" ${attrs(a, r.id)}>${icon("check")}È suo</button>
            <button class="btn small outline" data-action="compare-notmine" ${attrs(a, r.id)}>${icon("hidden")}Non è suo</button></div></div>`;
}

function songMenu(a, s) {
    const open = (label, url) => (safeUrl(url)
        ? `<a href="${esc(url)}" target="_blank" rel="noopener">${icon("external", 20)}<span>${label}</span></a>` : "");
    sheet(`<div class="row">${cover(s.cover, "featuring", "mid")}<div class="grow"><h2 id="dialog-title">${esc(s.title)}</h2>
        <p class="meta">${esc([s.artists.join(", "), s.date && shortDate(s.date)].filter(Boolean).join(" · "))}</p></div></div>`,
    open("Apri su Spotify", spotifySearchUrl(s.artists[0] || a.nome, s.title)) + open("Apri su Deezer", s.link)
        + `<button class="red line" data-action="compare-hide" ${attrs(a, s.key)}>${icon("hidden", 20)}<span>Non è suo<small>L’ha fatta un omonimo: la nascondo</small></span></button>`);
}

export async function compareAction(button) {
    const { action, id, key } = button.dataset;
    const a = savedArtist(id);
    const uid = account.user?.uid;
    if (!a || !uid) return;
    if (action === "compare-reload") {
        ensureCompareIn(id, true);
        render();
        return;
    }
    const { songs } = ensureCompareIn(id);
    const old = choicesOf(a);
    const song = songs.find((s) => s.key === key);
    if (action === "compare-menu") {
        if (song) songMenu(a, song);
        return;
    }
    const now = Date.now();
    let next;
    if (action === "compare-heard" && song) next = toggleHeard(old, song, now);
    if (action === "compare-hide" && song) next = choose(old, [key], NOT_MINE, now);
    if (action === "compare-back") next = forget(old, key);
    if (action === "compare-mine" || action === "compare-notmine") {
        const record = splitSongs(songs, old).toConfirm.find((r) => r.id === key);
        if (record) next = choose(old, record.songs.map((s) => s.key), action === "compare-mine" ? MINE : NOT_MINE, now);
    }
    if (!next) return;
    shared.actionError = "";
    try {
        await updateArtist(uid, id, { compare: next }, a);
    } catch (err) {
        shared.actionError = explainError(err);
        render();
    }
}
