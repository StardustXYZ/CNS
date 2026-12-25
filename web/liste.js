// The list pages: Controllare (with the archive) and Recuperando.
import { fansLabel } from "./deezer.js";
import { arrange, groupReleases } from "./discografia.js";
import { NOT_MINE, progress, visibleGroups } from "./segnalibro.js";
import { bookmarkBar, esc, icon, pageStatus, photo, shortDate, yearOf } from "./ui.js";
import { discographies, LISTS, shared } from "./stato.js";
import { dateTime, fold, header, inList, notAllowed, notices, plural, twoColumns } from "./comuni.js";
import { laterCard } from "./dopo.js";
import { novitaSeen } from "./novita.js";
import { readSavedDiscography } from "./uscite.js";
import { artistQueue, marksOf, savedQueue } from "./recupero.js";

const STALE_CHECK_HOURS = 9; // the check runs every 3 hours: after 9 the app warns

/** The last release of an artist of Controllare: from the Novità or the discography saved here (nothing is downloaded). */
function latestRelease(a) {
    const marks = marksOf(a);
    const fresh = shared.novita.list.filter((n) => n.artista_id === a.id)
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
    if (shared.github.state === "loading") return "Leggo l’ultimo controllo…";
    if (shared.github.state === "error") return `<span class="error">${esc(shared.github.error)}</span>`;
    const when = shared.github.data?.ultimo_contatto?.toDate?.();
    if (!when) return "Nessun controllo finora.";
    const late = Date.now() - when.getTime() > STALE_CHECK_HOURS * 36e5 // three runs in a row missing
        ? `<br><span class="warn">In ritardo: GitHub non controlla da più di ${STALE_CHECK_HOURS} ore.</span>` : "";
    return `Ultimo controllo ${esc(dateTime(when))}.${late}`;
}

/** Controllare and Recuperando: the artists in the list, with the button to add more. */
function listPage(lista, subtitle, empty, extra = "", after = "") {
    const list = inList(lista);
    const add = `<a class="btn primary add" href="#/cerca?lista=${lista}">${icon("add")}Aggiungi un artista</a>`;
    const side = header(LISTS[lista].label, subtitle, add.replace("add\"", "add add-top\"")) + notices() + (list.length ? extra + laterCard() : "");
    let main;
    if (shared.artists.state === "error" && !notAllowed()) {
        main = pageStatus({ title: "Non riesco a leggere le liste", detail: shared.artists.error, disc: "red",
            actions: `<button class="btn" data-action="reload">${icon("retry")}Riprova</button>` });
    } else if (list.length) main = `<div class="artists">${list.map(artistCard).join("")}</div>`;
    else if (shared.artists.state === "loading") main = pageStatus({ title: "Carico le tue liste", detail: "Un momento.", disc: "spin" });
    else main = pageStatus({ ...empty, disc: "grey", actions: `<span class="only-phone">${add}</span>` });
    return twoColumns(side, main + after);
}

export function pageControllare() {
    const archived = inList("archivio");
    const status = `<div class="card list-status"><span class="dot">${plural(inList("controllare").length, "artista", "artisti")}</span>
        <span class="faint">${checkStatus()}</span></div>`;
    return listPage("controllare", "Ti avviso quando esce qualcosa di nuovo.",
        { title: "Nessun artista da controllare", detail: "Aggiungi chi segui: ti avviso quando pubblica qualcosa." }, status,
        archived.length ? fold("archivio", "after-line", `Archivio (${archived.length})`,
            `<p class="muted">Niente avvisi per questi artisti.</p><div class="artists">${archived.map(artistCard).join("")}</div>`) : "");
}

export function pageRecuperando() {
    return listPage("recuperando", "Le discografie che stai ascoltando, dall’inizio.",
        { title: "Niente da recuperare", detail: "Aggiungi un artista di cui vuoi ascoltare tutto, dal primo album." });
}
