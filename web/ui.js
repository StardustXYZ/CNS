// The pieces every page is made of, with the shapes of the Android app (mobile/lib/widgets):
// icons, covers, photos, record, bookmark bar, dates in words, windows and the menu from the bottom.
import { safeUrl } from "./deezer.js";
import { KINDS } from "./discografia.js";

export const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

const ICONS = {
    controllare: '<path d="M6 8a6 6 0 1 1 12 0c0 7 3 9 3 9H3s3-2 3-9"/><path d="M10.3 21a1.94 1.94 0 0 0 3.4 0"/>',
    recuperando: '<circle cx="9" cy="12" r="7"/><circle cx="9" cy="12" r="2"/><path d="M16 5.5a7 7 0 0 1 0 13"/><path d="M19 4a9 9 0 0 1 0 16"/>',
    novita: '<path d="M12 3v4M12 17v4M3 12h4M17 12h4M5.6 5.6l2.8 2.8M15.6 15.6l2.8 2.8M18.4 5.6l-2.8 2.8M8.4 15.6l-2.8 2.8"/>',
    impostazioni: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3h.1a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8v.1a1.7 1.7 0 0 0 1.5 1h.1a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>',
    back: '<path d="m15 18-6-6 6-6"/>',
    next: '<path d="m9 18 6-6-6-6"/>',
    calendar: '<rect x="4" y="5" width="16" height="15" rx="2"/><path d="M4 10h16M8 3v3M16 3v3"/>',
    edit: '<path d="m4 20 1-5L16 4l4 4L9 19z"/>',
    external: '<path d="M7 17 17 7M8 7h9v9"/>',
    add: '<path d="M12 5v14M5 12h14"/>',
    check: '<path d="M20 6 9 17l-5-5"/>',
    skip: '<path d="m5 5 10 7-10 7zM19 5v14"/>',
    undo: '<path d="M9 14 4 9l5-5"/><path d="M4 9h11a5 5 0 0 1 0 10h-3"/>',
    upto: '<path d="M5 4v16M9 12h11"/><path d="m16 8 4 4-4 4"/>',
    remove: '<path d="M3 6h18"/><path d="M8 6V4h8v2"/><path d="M6 6l1 15h10l1-15"/>',
    hidden: '<path d="M3 3l18 18"/><path d="M10.6 6.1A9.8 9.8 0 0 1 12 6c5.500 0 9 6 9 6a16 16 0 0 1-2.600 3.200"/><path d="M6.500 7.500A16 16 0 0 0 3 12s3.500 6 9 6a9 9 0 0 0 4-1"/><path d="M10 10a3 3 0 0 0 4 4"/>',
    search: '<circle cx="11" cy="11" r="7"/><path d="m21 21-4.3-4.3"/>',
    copy: '<rect x="9" y="9" width="12" height="12" rx="2"/><path d="M5 15V5a2 2 0 0 1 2-2h10"/>',
    retry: '<path d="M20 11a8 8 0 0 0-14-4L4 9"/><path d="M4 4v5h5"/><path d="M4 13a8 8 0 0 0 14 4l2-2"/><path d="M20 20v-5h-5"/>',
    warning: '<path d="M12 4 2.500 20h19z"/><path d="M12 10v4M12 17h.01"/>',
    more: '<g fill="currentColor" stroke="none"><circle cx="5" cy="12" r="2.4"/><circle cx="12" cy="12" r="2.4"/><circle cx="19" cy="12" r="2.4"/></g>',
};

export const icon = (name, size = 18) =>
    `<svg class="icon" aria-hidden="true" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${ICONS[name]}</svg>`;

// ------------------------------------------------------------------ pictures

/** The artist's photo over the initials, which stay when there is no photo (or it does not load). */
export function photo(src, name, cls = "") {
    const words = String(name || "").trim().split(/\s+/).filter(Boolean);
    const letters = words.slice(0, 2).map((w) => [...w][0]).join("").toUpperCase();
    const tint = [...String(name || "")].reduce((sum, c) => sum + c.codePointAt(0), 0) % 7;
    return `<span class="photo tint-${tint} ${cls}" aria-hidden="true"><span>${esc(letters)}</span>${picture(src)}</span>`;
}

/** The cover over a small disc in the colour of the release kind. */
export const cover = (src, kind, cls = "") =>
    `<span class="cover kind-${KINDS[kind] ? kind : "altro"} ${cls}" aria-hidden="true">${picture(src)}</span>`;

const picture = (src) => (safeUrl(src) ? `<img src="${esc(src)}" alt="" loading="lazy" referrerpolicy="no-referrer">` : "");

// A photo that does not load leaves the initials (or the disc) in view
globalThis.document?.addEventListener?.("error", (e) => {
    if (e.target.matches?.(".photo img, .cover img")) e.target.remove();
}, true);

export const vinyl = (cls = "") => `<span class="vinyl ${cls}" aria-hidden="true"></span>`;

/** The bookmark: the groove, the part already listened to and the slider. */
export function bookmarkBar(done, total) {
    const percent = total ? Math.round((done / total) * 100) : 0;
    return `<span class="groove" role="progressbar" aria-label="${done} di ${total}" aria-valuenow="${percent}" aria-valuemin="0" aria-valuemax="100" style="--done:${percent}%"><span></span></span>`;
}

// ------------------------------------------------------------------ labels and buttons

export const kindTag = (kind) => `<span class="kind kind-${KINDS[kind] ? kind : "altro"}">${esc(KINDS[kind]?.label || "Uscita")}</span>`;

/** Links to listen: only web addresses become a button. */
export const links = (...pairs) => `<span class="links">${pairs.filter(([, url]) => safeUrl(url)).map(([name, url]) =>
    `<a class="btn small" href="${esc(url)}" target="_blank" rel="noopener">${icon("external", 16)}${esc(name)}</a>`).join("")}</span>`;

/** A full page message: record, title, explanation and what to do. */
export const pageStatus = ({ title, detail = "", actions = "", disc = "" }) =>
    `<div class="status" role="status">${vinyl(disc)}<h2>${esc(title)}</h2>${detail ? `<p>${esc(detail)}</p>` : ""}${actions}</div>`;

// ------------------------------------------------------------------ dates in words

const MONTHS = ["gennaio", "febbraio", "marzo", "aprile", "maggio", "giugno", "luglio", "agosto", "settembre", "ottobre", "novembre", "dicembre"];
const DAYS = ["domenica", "lunedì", "martedì", "mercoledì", "giovedì", "venerdì", "sabato"];

function parts(iso) {
    const m = /^(\d{4})-(\d\d)-(\d\d)/.exec(iso || "");
    const month = m && MONTHS[Number(m[2]) - 1];
    return month ? { year: Number(m[1]), month, day: Number(m[3]) } : null;
}

/** "3 feb", with the year when it is not the current one. */
export function shortDate(iso, year = new Date().getFullYear()) {
    const d = parts(iso);
    if (!d) return "data sconosciuta";
    return `${d.day} ${d.month.slice(0, 3)}${d.year === year ? "" : ` ${d.year}`}`;
}

/** "marzo", or "" if the date cannot be read. */
export const monthOf = (iso) => parts(iso)?.month || "";
export const yearOf = (iso) => String(parts(iso)?.year ?? "data sconosciuta");

/** "venerdì 7 marzo". */
export function longDate(iso) {
    const d = parts(iso);
    if (!d) return "data sconosciuta";
    return `${DAYS[new Date(`${iso.slice(0, 10)}T12:00:00`).getDay()]} ${d.day} ${d.month}`;
}

/** "del 2 febbraio", for the window of the backup ("" if the date cannot be read). */
export function dayOf(iso, year = new Date().getFullYear()) {
    const when = new Date(iso || "");
    if (Number.isNaN(when.getTime())) return "";
    const day = when.getDate();
    return `${day === 8 || day === 11 ? "dell’" : "del "}${day} ${MONTHS[when.getMonth()]}${when.getFullYear() === year ? "" : ` ${when.getFullYear()}`}`;
}

// ------------------------------------------------------------------ windows

function openDialog(cls, content) {
    const box = document.createElement("dialog");
    box.className = cls;
    box.innerHTML = content;
    box.setAttribute("aria-labelledby", "dialog-title");
    box.addEventListener("click", (e) => {
        // A touch on the dark part (the dialog itself, not what is inside) closes it
        if (e.target === box) box.close();
    });
    box.addEventListener("close", () => box.remove());
    document.body.appendChild(box);
    box.showModal();
    return box;
}

/** Ask before doing something: true only with the confirm button. */
export function ask({ title, text, warning = "", confirm, danger = false, glyph = "" }) {
    return new Promise((resolve) => {
        const box = openDialog("ask", `<form method="dialog">
            ${glyph ? `<span class="round${glyph === "remove" ? " red" : ""}">${icon(glyph, 26)}</span>` : ""}
            <h2 id="dialog-title">${esc(title)}</h2><p>${esc(text)}</p>${warning ? `<p class="error">${esc(warning)}</p>` : ""}
            <div class="pair"><button class="btn" value="">Annulla</button>
            <button class="btn ${danger ? "danger" : "primary"}" value="ok">${esc(confirm)}</button></div></form>`);
        box.addEventListener("close", () => resolve(box.returnValue === "ok"));
    });
}

/** A window with some fields: what is in them ({name: value}), or null when it is closed without "confirm". */
export function form({ title, body, confirm }) {
    return new Promise((resolve) => {
        const box = openDialog("ask", `<form method="dialog"><h2 id="dialog-title">${esc(title)}</h2>${body}
            <div class="pair"><button class="btn" value="" formnovalidate>Annulla</button><button class="btn primary" value="ok">${esc(confirm)}</button></div></form>`);
        box.addEventListener("close", () => resolve(box.returnValue === "ok" ? Object.fromEntries(new FormData(box.querySelector("form"))) : null));
    });
}

/** The menu from the bottom of the screen; any choice closes it. */
export function sheet(head, options) {
    const box = openDialog("sheet", `<div class="handle" aria-hidden="true"></div>${head}<div class="options">${options}</div>`);
    box.querySelector(".options").addEventListener("click", (e) => {
        if (e.target.closest("a, button")) box.close();
    });
}
