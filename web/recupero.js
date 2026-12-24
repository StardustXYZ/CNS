// The bookmark of Recuperando in the artist page (its rules are in segnalibro.js).
import { explainError, updateArtist } from "./firebase.js";
import { groupReleases, KINDS } from "./discografia.js";
import { DEFAULT_KINDS, LISTENED, mark, marksByKey, markUpTo, NOT_MINE, progress, queueOf, SKIPPED, undoLast, unmark } from "./segnalibro.js";
import { ask, bookmarkBar, cover, esc, icon, kindTag, yearOf } from "./ui.js";
import { account, discographies, LISTS, shared } from "./stato.js";
import { savedArtist } from "./comuni.js";
import { render } from "./naviga.js";
import { ensureDiscography, readSavedDiscography, releaseOf } from "./uscite.js";

export const marksOf = (a) => marksByKey(a.fatte || {});

/** The kinds this artist's catch-up includes (saved per artist; compilations are out by default). */
export const kindsOf = (a) => (Array.isArray(a.tipi_recupero) && a.tipi_recupero.length ? a.tipi_recupero : DEFAULT_KINDS);

/** The artist's discography as a queue (null while it is not loaded). */
export function artistQueue(a) {
    const entry = ensureDiscography(a.id);
    if (entry.state !== "ok") return { entry, queue: null };
    return { entry, queue: queueOf(groupReleases(entry.releases, a.nome), a.fatte || {}, kindsOf(a)) };
}

/** The same queue from the copy saved here, without asking Deezer (Archivio). */
export function savedQueue(a) {
    const releases = discographies.get(a.id)?.releases || readSavedDiscography(a.id)?.releases;
    return { queue: releases?.length ? queueOf(groupReleases(releases, a.nome), a.fatte || {}, kindsOf(a)) : null };
}

/** The pills of the kinds, for what to catch up and for the alerts. */
export const kindPills = (a, action, chosen) => Object.entries(KINDS).map(([key, k]) =>
    `<button class="pill kind-${key}" data-action="${action}" data-id="${esc(a.id)}" data-kind="${key}" aria-pressed="${chosen.includes(key)}">
        ${chosen.includes(key) ? icon("check", 14) : ""}${esc(k.label)}</button>`).join("");

export function bookmarkSection(a) {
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
        const heard = queue.skipped ? `Ascoltate ${queue.listened}, saltate ${queue.skipped}.`
            : queue.total === 1 ? "Hai ascoltato l’unica uscita scelta." : `Hai ascoltato tutte e ${queue.total} le uscite scelte.`;
        body = a.fine_tenuta
            ? `<h2>Discografia finita</h2><p class="muted">Resta in Recuperando: le uscite nuove compariranno qui.</p>${undo}`
            : `<h2>Discografia finita</h2><p class="muted">${heard} Cosa ne facciamo?</p>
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

const DOUBLE_TAP_MS = 500;
let lastMark = -Infinity; // when "Ascoltato" or "Salta" was last pressed

/** After "Ascoltato" the same button is already about the next release: a tap too close is a double tap. */
function doubleTap(action) {
    if (!["bm-listened", "bm-skip", "bm-end"].includes(action)) return false;
    const now = performance.now();
    if (now - lastMark < DOUBLE_TAP_MS) return true;
    if (action !== "bm-end") lastMark = now;
    return false;
}

/** Ascoltato, Salta, Annulla, Arrivato qui, tipi, fine della discografia: saved in the artist's document. */
export async function bookmarkAction(target) {
    const uid = account.user?.uid;
    const a = savedArtist(target.dataset.id);
    if (!uid || !a) return;
    const { action, key, kind, choice } = target.dataset;
    if (doubleTap(action)) return;
    shared.actionError = "";
    shared.infoMessage = "";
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
            shared.infoMessage = `${a.nome} è passato in ${LISTS[choice].label}.`;
        }
    }
    if (!Object.keys(fields).length) return;
    // Just finished: with "sposta in automatico" the artist goes to Controllare at once
    if (fields.fatte && a.auto_sposta && a.lista === "recuperando") {
        const { queue } = artistQueue({ ...a, fatte: fields.fatte });
        if (queue?.finished) {
            fields.lista = "controllare";
            shared.infoMessage = `Discografia finita: ${a.nome} è passato in Controllare.`;
        }
    }
    try {
        await updateArtist(uid, a.id, fields, current);
    } catch (err) {
        shared.actionError = explainError(err);
        shared.infoMessage = "";
    }
    render();
}
