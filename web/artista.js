// The artist page: lists, note and alerts. The discography is in uscite.js, the bookmark in recupero.js.
import { addArtist, explainError, removeArtist, updateArtist } from "./firebase.js";
import { KINDS } from "./discografia.js";
import { ask, esc, icon, links, pageStatus, photo } from "./ui.js";
import { account, LISTS, search, shared } from "./stato.js";
import { notices, savedArtist, twoColumns } from "./comuni.js";
import { render } from "./naviga.js";
import { comingSection } from "./novita.js";
import { discographySection } from "./uscite.js";
import { compareSection } from "./apparizioni.js";
import { bookmarkSection, kindPills } from "./recupero.js";

export function pageArtist(id) {
    const a = savedArtist(id);
    if (!a) {
        if (shared.artists.state === "loading") return pageStatus({ title: "Carico l’artista", detail: "Un momento.", disc: "spin" });
        if (shared.artists.state === "error") {
            return pageStatus({ title: "Non riesco a leggere le liste", detail: shared.artists.error, disc: "red",
                actions: `<button class="btn" data-action="reload">${icon("retry")}Riprova</button>` });
        }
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
    return twoColumns(side + last("only-pc", "nota-pc"), discographySection(a) + compareSection(a) + last("only-phone", "nota"), "wide-side");
}

/** The kinds of release this person is told about for this artist (all, unless changed). */
const alertKindsOf = (a) => (Array.isArray(a.tipi_avviso) && a.tipi_avviso.length ? a.tipi_avviso : Object.keys(KINDS));

function alertsSection(a) {
    return `<div class="card"><h3>Avvisi</h3><p class="muted">Ti arriva una notifica quando ${esc(a.nome)} pubblica un’uscita di questi tipi.</p>
        <div class="pills" role="group" aria-label="Tipi di uscita da segnalare">${kindPills(a, "alert-kind", alertKindsOf(a))}</div></div>`;
}

export async function alertAction(button) {
    const uid = account.user?.uid;
    const a = savedArtist(button.dataset.id);
    if (!uid || !a) return;
    const kinds = alertKindsOf(a);
    const kind = button.dataset.kind;
    const next = kinds.includes(kind) ? kinds.filter((k) => k !== kind) : [...kinds, kind];
    if (!next.length) return; // at least one kind: to get none, move the artist to Recuperando or Archivio
    shared.actionError = "";
    try {
        await updateArtist(uid, a.id, { tipi_avviso: next });
    } catch (err) {
        shared.actionError = explainError(err);
        render();
    }
}

/** Add, move or remove an artist. Firestore keeps the change on the phone if offline and sends it later. */
export async function artistAction(button) {
    const { action, id, lista } = button.dataset;
    const uid = account.user?.uid;
    if (!uid) return;
    shared.actionError = "";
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
            // Without connection the answer comes only when the phone is online again: the page does not wait for it
            const removed = removeArtist(uid, id);
            location.hash = `#${back}`;
            await removed;
        }
    } catch (err) {
        shared.actionError = explainError(err);
        render();
    }
}

export async function saveNote(textarea) {
    const uid = account.user?.uid;
    const a = savedArtist(textarea.dataset.id);
    const nota = textarea.value.trim().slice(0, 500);
    if (!uid || !a || (a.nota || "") === nota) return;
    try {
        await updateArtist(uid, a.id, { nota });
    } catch (err) {
        shared.actionError = explainError(err);
        render();
    }
}
