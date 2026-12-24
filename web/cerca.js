// The search of an artist on Deezer, to add it to a list.
import { artistIdFromLink, fansLabel, getArtist, isShortLink, searchArtists } from "./deezer.js";
import { esc, icon, photo } from "./ui.js";
import { LISTS, search } from "./stato.js";
import { header, notices, plural, savedArtist } from "./comuni.js";
import { render } from "./naviga.js";

const SEARCH_DELAY_MS = 350; // wait for a pause in typing before asking Deezer

export function pageSearch(lista) {
    return `<div class="narrow stack"><div class="only-pc">${header(`Aggiungi a ${LISTS[lista].label}`)}</div>
        <label class="search">${icon("search", 20)}<input type="search" id="search" value="${esc(search.query)}" placeholder="Nome o link di Deezer"
            aria-label="Cerca un artista su Deezer" autocomplete="off" enterkeyhint="search"></label>
        <p class="faint">Scrivi un nome, oppure incolla il link di un artista Deezer.</p>${notices()}
        <div id="results" aria-live="polite">${searchResults(lista)}</div></div>`;
}

export function searchResults(lista) {
    if (search.state === "idle") return "";
    if (search.state === "loading") return `<p class="muted">Cerco su Deezer…</p>`;
    if (search.state === "error") return `<p class="error">${esc(search.error)}</p>`;
    if (!search.results.length) return `<p class="muted">Nessun artista trovato.</p>`;
    return search.results.map((a) => {
        const saved = savedArtist(a.id);
        const data = `data-action="add" data-id="${esc(a.id)}" data-lista="${lista}"`;
        let action = `<button class="btn small primary" ${data}>${icon("add")}Aggiungi</button>`;
        if (saved?.lista === lista) action = `<span class="ok row"><b>${icon("check", 16)} In lista</b></span>`;
        else if (saved) action = `<button class="btn small" ${data}>Sposta qui</button>`;
        return `<div class="artist-result row" style="padding:10px 0">${photo(a.picture, a.name)}
            <span class="grow"><b>${esc(a.name)}</b><br><span class="faint">${saved
                ? `Già in ${esc(LISTS[saved.lista]?.label || saved.lista)}`
                : `${esc(fansLabel(a.fans))} · ${plural(a.albums, "uscita", "uscite")}`}</span></span>${action}</div>`;
    }).join("");
}

/** The answers still on their way are for a text that is not in the box any more. */
function forgetAnswers() {
    clearTimeout(search.timer);
    search.seq += 1;
}

/** An empty search box, as when the page opens. */
export function resetSearch() {
    forgetAnswers();
    Object.assign(search, { query: "", state: "idle", results: [], error: "" });
}

export function scheduleSearch() {
    forgetAnswers();
    const query = search.query.trim();
    if (!query) {
        resetSearch();
        render();
        return;
    }
    if (isShortLink(query)) {
        Object.assign(search, { state: "error", results: [],
            error: "I link brevi di Deezer non si aprono dal sito: apri il link e incolla qui l’indirizzo lungo, oppure cerca il nome." });
        render();
        return;
    }
    search.state = "loading";
    render();
    search.timer = setTimeout(() => runSearch(query), SEARCH_DELAY_MS);
}

async function runSearch(query) {
    const seq = ++search.seq; // a slower older answer must not replace a newer one
    try {
        const id = artistIdFromLink(query);
        const results = id ? [await getArtist(id)] : await searchArtists(query);
        if (seq !== search.seq) return;
        Object.assign(search, { state: "ok", results, error: "" });
    } catch (err) {
        if (seq !== search.seq) return;
        Object.assign(search, { state: "error", results: [], error: `Ricerca non riuscita: ${err.message}. Controlla la connessione e riprova.` });
    }
    render();
}
