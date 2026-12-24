// Small helpers used by several pages.
import { esc, icon, shortDate } from "./ui.js";
import { account, shared } from "./stato.js";

export const pad = (n) => String(n).padStart(2, "0");
export const isoDay = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;

/** "oggi alle 15:17", "3 feb alle 09:17". */
export const dateTime = (d) => `${isoDay(d) === todayIso() ? "oggi" : shortDate(isoDay(d))} alle ${pad(d.getHours())}:${pad(d.getMinutes())}`;

export const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`;
export const openDetails = new Set(); // what is unfolded stays so when the page is drawn again

/** A part that unfolds: ``key`` tells it from the others. */
export const fold = (key, cls, label, body) => `<details class="${cls}" data-fold="${esc(key)}"${openDetails.has(key) ? " open" : ""}>
    <summary>${icon("next", 16)}${esc(label)}</summary>${body}</details>`;

const byName = (a, b) => (a.nome || "").localeCompare(b.nome || "", "it", { sensitivity: "base" });
export const savedArtist = (id) => shared.artists.list.find((a) => a.id === String(id));
export const inList = (lista) => shared.artists.list.filter((a) => a.lista === lista).sort(byName);

export function header(title, subtitle, action = "") {
    return `<div class="page-header"><h1>${esc(title)}</h1>${subtitle ? `<p>${esc(subtitle)}</p>` : ""}${action}</div>`;
}

/** The page in two parts: one after the other on the phone, side by side on the PC. */
export const twoColumns = (side, main, cls = "") => `<div class="two ${cls}"><div class="side">${side}</div><div class="main">${main}</div></div>`;

export function notices() {
    let text = shared.infoMessage ? `<p class="notice" role="status">${esc(shared.infoMessage)}</p>` : "";
    const problem = notAllowed()
        ? `Firebase non fa entrare il tuo account (${account.user.email || "senza email"}). Esci e rientra; se succede ancora, scrivi a chi gestisce CNS.`
        : shared.actionError;
    if (problem) text += `<p class="notice bad" role="alert">${esc(problem)}</p>`;
    return text;
}

/** Signed in, but Firebase refuses everything (e.g. the rules are not published yet). */
export const notAllowed = () => Boolean(account.user) && shared.artists.state === "error" && shared.artists.code === "permission-denied";

export const todayIso = () => isoDay(new Date());

/** Without connection Firestore keeps a change and answers only when it is sent: after a while ``tell`` says so. */
export const WAITING = "Sei senza connessione: si salva da solo quando torna la rete.";
export async function tellIfSlow(saving, tell) {
    const timer = setTimeout(tell, 4000);
    try {
        await saving;
    } finally {
        clearTimeout(timer);
    }
}
