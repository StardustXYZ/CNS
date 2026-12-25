// "Da ascoltare" and "Voto e nota" (their rules are in ascolto.js).
import { explainError, updateArtist } from "./firebase.js";
import { groupReleases } from "./discografia.js";
import { laterNote, laterOf, MAX_NOTE, MAX_VOTE, notesOf, voteOf, withVote } from "./ascolto.js";
import { LISTENED, mark, marksByKey } from "./segnalibro.js";
import { cover, esc, form, icon, pageStatus, yearOf } from "./ui.js";
import { account, shared } from "./stato.js";
import { header, notices, plural, savedArtist, twoColumns } from "./comuni.js";
import { artistQueue, kindsOf } from "./recupero.js";
import { render } from "./naviga.js";
import { releaseOf } from "./uscite.js";

const attrs = (id, key) => `data-id="${esc(id)}" data-key="${esc(key)}"`;

/** The way to the page, in the lists; nothing when it is empty. */
export function laterCard() {
    const count = laterOf(shared.artists.list).length;
    return count ? `<a class="btn" href="#/ascoltare">${icon("recuperando")}Da ascoltare: ${plural(count, "uscita", "uscite")}</a>` : "";
}

export function pageLater() {
    const rows = laterOf(shared.artists.list).map((r) => `<div class="release">${cover(r.cover, r.kind)}
        <div class="grow"><p class="title">${esc(r.title)}</p>
            <p class="meta"><a href="#/artista/${esc(r.artist.id)}">${esc(r.artist.nome)}</a>${r.date ? ` · ${esc(yearOf(r.date))}` : ""}</p></div>
        <button class="btn small dots" data-action="later-heard" ${attrs(r.artist.id, r.key)} aria-label="Ascoltata: ${esc(r.title)}">${icon("check", 20)}</button>
        <button class="btn small dots" data-action="later-remove" ${attrs(r.artist.id, r.key)} aria-label="Togli ${esc(r.title)}">${icon("remove", 20)}</button></div>`);
    const empty = shared.artists.state === "loading" ? pageStatus({ title: "Carico le tue liste", detail: "Un momento.", disc: "spin" })
        : pageStatus({ title: "Niente da ascoltare", detail: "Dai tre puntini di un’uscita scegli «Ascolta più tardi»: la trovi qui.", disc: "grey" });
    return twoColumns(header("Da ascoltare", "Le uscite che hai messo da parte.") + notices(), rows.length ? `<div class="releases">${rows.join("")}</div>` : empty);
}

/** The key of a Novità among its artist's releases. */
export const novitaGroup = (n, a) => groupReleases([{ id: n.id, title: n.titolo, type: n.tipo, date: n.data || "", cover: n.copertina, link: n.link }], a.nome)[0];

/** "Ascolta più tardi" of a Novità, while its artist is in the lists. */
export function novitaLater(n) {
    const a = savedArtist(n.artista_id);
    const g = a && novitaGroup(n, a);
    if (!g) return "";
    const there = Object.hasOwn(notesOf(a.ascoltare), g.key);
    return `<button class="btn small quiet" data-action="later-novita" data-id="${esc(a.id)}" data-key="${esc(n.id)}">${there ? "Togli da «Da ascoltare»" : "Ascolta più tardi"}</button>`;
}

async function askVote(a, key, title) {
    const { vote, note } = voteOf(a, key);
    const choice = (v) => `<label class="pill"><input type="radio" name="voto" value="${v}"${v === vote ? " checked" : ""}> ${v || "No"}</label>`;
    const answer = await form({ title, confirm: "Salva", body: `<div class="pills" role="radiogroup" aria-label="Voto">${[...Array(MAX_VOTE + 1).keys()].map(choice).join("")}</div>
        <textarea name="nota" rows="3" maxlength="${MAX_NOTE}" aria-label="Nota" placeholder="Cosa ne pensi (facoltativo)">${esc(note)}</textarea>` });
    return answer && { vote: Number(answer.voto) || 0, note: String(answer.nota || "") };
}

const DOUBLE_TAP_MS = 500;
let lastGone = -Infinity; // the next row takes the place of the one just gone: a tap too close is a double tap

export async function laterAction(button) {
    const uid = account.user?.uid;
    const { action, id, key } = button.dataset;
    let a = savedArtist(id);
    if (!uid || !a) return;
    if (action === "later-heard" || action === "later-remove") {
        if (performance.now() - lastGone < DOUBLE_TAP_MS) return;
        lastGone = performance.now();
    }
    shared.infoMessage = "";
    const later = notesOf(a.ascoltare);
    const fields = {};
    const toggle = (g) => {
        fields.ascoltare = { ...later };
        if (Object.hasOwn(later, g.key)) delete fields.ascoltare[g.key];
        else fields.ascoltare[g.key] = laterNote(g.main, g.kind, Date.now());
    };
    if (action === "later-toggle") {
        const g = releaseOf(a, key);
        if (g) toggle(g);
    } else if (action === "later-novita") {
        const n = shared.novita.list.find((x) => x.id === key);
        if (n) toggle(novitaGroup(n, a));
    } else if (action === "later-remove" || action === "later-heard") {
        const kind = later[key]?.tipo;
        fields.ascoltare = { ...later };
        delete fields.ascoltare[key];
        const marks = marksByKey(a.fatte || {});
        // In Recuperando it counts in the bookmark too, also when it had been skipped
        if (action === "later-heard" && a.lista === "recuperando" && kindsOf(a).includes(kind)) {
            fields.fatte = mark(marks, key, LISTENED);
            if (a.auto_sposta && artistQueue({ ...a, fatte: fields.fatte }).queue?.finished) {
                fields.lista = "controllare";
                shared.infoMessage = `Discografia finita: ${a.nome} è passato in Controllare.`;
            }
        }
    } else if (action === "later-vote") {
        const answer = await askVote(a, key, releaseOf(a, key)?.main.title || "Voto e nota");
        a = savedArtist(id); // as it is now: the window may have been open for a while
        if (!answer || !a || account.user?.uid !== uid) return;
        fields.voti = withVote(notesOf(a.voti), key, answer.vote, answer.note, Date.now());
    }
    if (!Object.keys(fields).length) return;
    shared.actionError = "";
    try {
        await updateArtist(uid, id, fields, a);
    } catch (err) {
        shared.actionError = explainError(err);
        shared.infoMessage = "";
    }
    render();
}
