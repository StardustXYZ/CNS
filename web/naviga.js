// Which page is shown, chosen by the hash (#/, #/recuperando, …), and how it is drawn.
import { esc, icon } from "./ui.js";
import { account, LISTS, shared } from "./stato.js";
import { inList, savedArtist } from "./comuni.js";
import { pageWelcome } from "./account.js";
import { pageControllare, pageRecuperando } from "./liste.js";
import { markNovitaSeen, pageNovita, unseenNovita } from "./novita.js";
import { pageCalendar } from "./calendario.js";
import { pageLater } from "./dopo.js";
import { pageSearch, searchResults } from "./cerca.js";
import { pageArtist } from "./artista.js";
import { pageImpostazioni } from "./impostazioni.js";

export const PAGES = [
    { path: "/", key: "controllare", label: "Controllare", render: pageControllare },
    { path: "/recuperando", key: "recuperando", label: "Recuperando", render: pageRecuperando },
    { path: "/novita", key: "novita", label: "Novità", render: pageNovita },
    { path: "/impostazioni", key: "impostazioni", label: "Impostazioni", render: pageImpostazioni },
];

export function route() {
    const hash = location.hash.replace(/^#/, "") || "/";
    const [path, query] = hash.split("?");
    return { path, params: new URLSearchParams(query || "") };
}

/** The Deezer code of the artist whose page is open, "" elsewhere. */
export function shownArtist() {
    const { path } = route();
    return path.startsWith("/artista/") ? path.slice("/artista/".length) : "";
}

/** The page to draw: a menu page, the search or an artist. ``tab`` is the menu entry to highlight. */
export function currentView() {
    const { path, params } = route();
    if (path === "/cerca") {
        const lista = params.get("lista") === "recuperando" ? "recuperando" : "controllare";
        return { key: "cerca", tab: lista, label: "Aggiungi un artista", render: () => pageSearch(lista) };
    }
    if (path === "/calendario") return { key: "calendario", tab: "novita", label: "Calendario", render: pageCalendar };
    if (path === "/ascoltare") return { key: "ascoltare", tab: "recuperando", label: "Da ascoltare", render: pageLater };
    if (path.startsWith("/artista/")) {
        const id = shownArtist();
        const a = savedArtist(id);
        const tab = a?.lista === "recuperando" ? "recuperando" : "controllare";
        return { key: "artista", tab, label: a?.nome || "Artista", render: () => pageArtist(id) };
    }
    const page = PAGES.find((p) => p.path === path) || PAGES[0];
    return { ...page, tab: page.key };
}

export function render() {
    const view = currentView();
    const app = document.getElementById("app");
    const typing = document.activeElement;
    if (typing?.id === "search" && view.key === "cerca" && app.querySelector("#results")) {
        // Typing a search: redraw only the results, so the box keeps the focus and the keyboard
        app.querySelector("#results").innerHTML = searchResults(route().params.get("lista") === "recuperando" ? "recuperando" : "controllare");
    } else if (("nota" in (typing?.dataset || {}) && view.key === "artista") || (typing?.id === "ntfy-topic" && view.key === "impostazioni")
        || ("song" in (typing?.dataset || {}) && view.key === "artista")) {
        // Writing in a box: leave the page as it is until the box is left
    } else {
        app.innerHTML = account.user ? view.render() : pageWelcome();
        if (shared.swipeDirection) {
            app.classList.remove("swipe-next", "swipe-prev");
            void app.offsetWidth; // restart the animation
            app.classList.add(`swipe-${shared.swipeDirection}`);
            shared.swipeDirection = "";
        }
    }
    document.title = `${view.label} – CNS`;
    const sub = Boolean(account.user) && ["cerca", "artista", "ascoltare", "calendario"].includes(view.key);
    document.body.classList.toggle("sub", sub);
    document.getElementById("sub-bar").innerHTML = sub ? `<a href="#${PAGES.find((p) => p.key === view.tab).path}" aria-label="Indietro">${icon("back", 24)}</a>
        <span>${view.key === "cerca" ? `Aggiungi a ${LISTS[view.tab].label}` : ""}</span>` : "";
    renderNav(view.tab);
}

function renderNav(active) {
    if (active === "novita") markNovitaSeen();
    const counts = account.user
        ? { controllare: inList("controllare").length, recuperando: inList("recuperando").length, novita: unseenNovita() }
        : {};
    const nav = document.getElementById("nav-links");
    nav.hidden = !account.user;
    nav.innerHTML = PAGES.map((p) => {
        const n = counts[p.key];
        return `<a href="#${p.path}" class="${active === p.key ? "active" : ""}"${active === p.key ? ' aria-current="page"' : ""}>${icon(p.key, 22)}${esc(p.label)}${n ? ` <span class="count${p.key === "novita" ? " new" : ""}">${n}</span>` : ""}</a>`;
    }).join("");
}
