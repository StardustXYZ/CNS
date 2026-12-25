// The Novità page: the new releases and the announced ones (In arrivo).
import { explainError, removeNovita } from "./firebase.js";
import { safeUrl } from "./deezer.js";
import { KINDS, spotifySearchUrl } from "./discografia.js";
import { calendarLink } from "./calendario.js";
import { ask, cover, esc, icon, kindTag, links, longDate, pageStatus, shortDate } from "./ui.js";
import { account, shared, TOPIC_PATTERN } from "./stato.js";
import { dateTime, header, isoDay, notices, todayIso, twoColumns } from "./comuni.js";
import { render } from "./naviga.js";
import { novitaLater } from "./dopo.js";

const NOVITA_SEEN_KEY = "cns.novita.vista"; // when Novità was last opened on this phone (for the menu count)

export function pageNovita() {
    const coming = comingSoon();
    let side = header("Novità", "Le uscite nuove degli artisti in Controllare.") + notices();
    if (!TOPIC_PATTERN.test(shared.userSettings.data.ntfy || "") && shared.userSettings.state === "ok") {
        side += `<p class="muted">Per ricevere gli avvisi dal web scrivi il tuo argomento ntfy in <a href="#/impostazioni">Impostazioni</a>. Con l’app Android non serve.</p>`;
    }
    if (coming.length || shared.novita.list.length) side += `<a class="btn" href="#/calendario">${icon("calendar")}Calendario delle uscite</a>`;
    if (coming.length) side += `<h2 class="eyebrow aqua">In arrivo</h2>${coming.map(announcementCard).join("")}`;
    let main;
    if (shared.novita.state === "error") main = pageStatus({ title: "Non riesco a leggere le Novità", detail: shared.novita.error, disc: "red" });
    else if (shared.novita.list.length) {
        main = `<div class="between"><h2 class="eyebrow">Uscite nuove</h2><button class="link" data-action="novita-clear">Svuota</button></div>
            <div class="releases grid">${shared.novita.list.map(novitaRow).join("")}</div>`;
    } else if (shared.novita.state === "loading") main = pageStatus({ title: "Carico le Novità", detail: "Un momento.", disc: "spin" });
    else main = pageStatus({ title: "Nessuna novità per ora", detail: "Quando un artista di Controllare pubblica qualcosa, la trovi qui.", disc: "grey" });
    return twoColumns(side, main);
}

/** The announced releases from today on (of one artist, or all), soonest first. */
function comingSoon(artistId = null) {
    const today = todayIso();
    return shared.anteprime.list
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
        ${links(["Spotify", spotifyOf(n)], ["Apple Music", n.link])}${n.data === todayIso() ? "" : calendarLink(n)}</div>`;
}

export function comingSection(a) {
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
            ${links(["Spotify", spotifyOf(n)], ["Deezer", n.link])}${novitaLater(n)}</div></div>`;
}

/** How many Novità arrived since the page was last opened on this phone. */
export function novitaSeen() {
    try { return Number(localStorage.getItem(NOVITA_SEEN_KEY)) || 0; } catch { return 0; /* private mode */ }
}

export function unseenNovita() {
    const seen = novitaSeen();
    return shared.novita.list.filter((n) => (n.notificata?.toMillis?.() || 0) > seen).length;
}

export function markNovitaSeen() {
    // The phone's clock may be behind GitHub's: everything on the page counts as seen anyway
    const last = Math.max(Date.now(), ...shared.novita.list.map((n) => n.notificata?.toMillis?.() || 0));
    try { localStorage.setItem(NOVITA_SEEN_KEY, String(last)); } catch { /* private mode */ }
}

export async function clearNovita() {
    const uid = account.user?.uid;
    if (!uid || !shared.novita.list.length) return;
    const ids = shared.novita.list.map((n) => n.id); // only the ones counted in the window
    if (!(await ask({ title: "Svuotare le Novità?", confirm: "Svuota", danger: true,
        text: ids.length === 1 ? "Cancello l’unica uscita nuova, anche nell’app Android. Resta nella discografia dell’artista."
            : `Cancello tutte le ${ids.length} uscite nuove, anche nell’app Android. Restano nelle discografie degli artisti.` }))) return;
    if (account.user?.uid !== uid) return;
    shared.actionError = "";
    try {
        await removeNovita(uid, ids);
    } catch (err) {
        shared.actionError = explainError(err);
        render();
    }
}
