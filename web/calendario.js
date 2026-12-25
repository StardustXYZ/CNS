// The calendar of the releases, and "Aggiungi al calendario" (the same rules as mobile/lib/data/release_labels.dart).
import { KINDS } from "./discografia.js";
import { shared } from "./stato.js";
import { cover, esc, icon, monthOf, pageStatus, yearOf } from "./ui.js";
import { header, notices, todayIso, twoColumns } from "./comuni.js";

/** Google Calendar with the day of a release already written, or "" without a valid day. */
export function calendarUrl(n) {
    const day = new Date(`${n.data}T12:00:00Z`);
    if (!/^\d{4}-\d\d-\d\d$/.test(n.data || "") || Number.isNaN(day.getTime()) || day.toISOString().slice(0, 10) !== n.data) return "";
    const next = new Date(day.getTime() + 864e5).toISOString().slice(0, 10); // the end day is not included
    const plain = (iso) => iso.replaceAll("-", "");
    const params = new URLSearchParams({ action: "TEMPLATE", text: `Esce ${n.titolo} (${n.artista})`, dates: `${plain(n.data)}/${plain(next)}`,
        details: `${KINDS[n.tipo]?.label || "Uscita"} di ${n.artista}` });
    return `https://calendar.google.com/calendar/render?${params}`;
}

export const calendarLink = (n) => (calendarUrl(n)
    ? `<a class="btn small quiet" href="${esc(calendarUrl(n))}" target="_blank" rel="noopener">${icon("calendar", 16)}Aggiungi al calendario</a>` : "");

/** [["dicembre 2026", releases], …]: the announced ones from the first, the ones already out from the last. */
export function calendarOf(anteprime, novita, today) {
    const valid = (n) => Boolean(monthOf(n.data));
    const byDay = (a, b) => a.data.localeCompare(b.data) || (a.titolo || "").localeCompare(b.titolo || "");
    const months = (list) => [...list.reduce((map, n) => {
        const name = `${monthOf(n.data)} ${yearOf(n.data)}`;
        return map.set(name, [...(map.get(name) || []), n]);
    }, new Map())];
    return { coming: months(anteprime.filter((n) => valid(n) && n.data >= today).sort(byDay)),
        out: months(novita.filter((n) => valid(n) && n.data <= today).sort(byDay).reverse()) };
}

const dayRow = (n, coming) => `<div class="release"><b class="day" aria-hidden="true">${Number(n.data.slice(8, 10))}</b>${cover(n.copertina, n.tipo)}
    <div class="grow"><p class="title">${esc(n.titolo)}</p><p class="meta"><a href="#/artista/${esc(n.artista_id)}">${esc(n.artista)}</a></p>${coming ? calendarLink(n) : ""}</div></div>`;

export function pageCalendar() {
    const { coming, out } = calendarOf(shared.anteprime.list, shared.novita.list, todayIso());
    const part = (title, cls, months, soon) => (months.length ? `<h2 class="eyebrow ${cls}">${title}</h2>${months.map(([name, list]) =>
        `<h3>${esc(name)}</h3><div class="releases">${list.map((n) => dayRow(n, soon)).join("")}</div>`).join("")}` : "");
    const body = part("In arrivo", "aqua", coming, true) + part("Già uscite", "", out, false);
    const loading = shared.novita.state === "loading";
    return twoColumns(header("Calendario", "Le uscite annunciate e quelle nuove, mese per mese.") + notices(), body || (loading
        ? pageStatus({ title: "Carico le uscite", detail: "Un momento.", disc: "spin" })
        : pageStatus({ title: "Il calendario è vuoto", detail: "Qui trovi le uscite annunciate e quelle nuove degli artisti in Controllare.", disc: "grey" })));
}
