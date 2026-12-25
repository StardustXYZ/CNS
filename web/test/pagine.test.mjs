// The pages with a fake browser and a fake Firebase: slow answers, no connection, refusals.
import assert from "node:assert/strict";
import { registerHooks } from "node:module";
import { beforeEach, test } from "node:test";
import { finto } from "./firebase_finto.mjs";

registerHooks({
    resolve: (specifier, context, next) => (specifier.startsWith("https://www.gstatic.com/")
        ? { url: new URL("./firebase_finto.mjs", import.meta.url).href, shortCircuit: true } : next(specifier, context)),
});

const element = () => ({ innerHTML: "", dataset: {}, style: {}, classList: { toggle() {}, add() {}, remove() {} },
    addEventListener() {}, setAttribute() {}, querySelector: () => element(), remove() {}, close() {}, focus() {}, blur() {} });
const elements = new Map();
const listeners = {};
const saved = new Map();
const byId = (id) => elements.get(id) ?? elements.set(id, element()).get(id);
globalThis.location = { hostname: "", search: "", hash: "" };
globalThis.localStorage = { getItem: (k) => saved.get(k) ?? null, setItem: (k, v) => saved.set(k, v) };
globalThis.window = { addEventListener: (name, handler) => { listeners[name] = handler; }, scrollTo() {} };
globalThis.document = {
    activeElement: null, body: { ...element(), appendChild() {} }, head: { appendChild() {} },
    getElementById: (id) => (["search", "ntfy-topic"].includes(id) ? null : byId(id)),
    addEventListener() {},
    // A window that asks: the test presses the confirm button
    createElement: () => {
        const closing = [];
        return { ...element(), returnValue: "ok", showModal() { setTimeout(() => closing.forEach((f) => f())); },
            addEventListener(name, f) { if (name === "close") closing.push(f); } };
    },
};
await import("../app.js");
const { search, shared, backupStatus } = await import("../stato.js");
const { render } = await import("../naviga.js");
const { scheduleSearch } = await import("../cerca.js");
const { artistAction } = await import("../artista.js");
const { clearNovita, unseenNovita, markNovitaSeen } = await import("../novita.js");
const { bookmarkAction, bookmarkSection } = await import("../recupero.js");
const { ntfyAction, restoreBackup, saveAlert } = await import("../impostazioni.js");
const { discographies } = await import("../stato.js");
const { laterAction } = await import("../dopo.js");
const { compareAction, typeSong } = await import("../apparizioni.js");

const wait = (ms = 5) => new Promise((resolve) => { setTimeout(resolve, ms); });
const page = () => byId("app").innerHTML;
const AVA = { id: "1", nome: "Ava Max", lista: "controllare" };
const stamp = (ms) => ({ toMillis: () => ms, toDate: () => new Date(ms) });

function signIn(uid = "io") {
    finto.onUser({ uid, displayName: "Prova", email: "prova@example.com" });
    shared.artists = { state: "ok", list: [AVA], error: "" };
}

beforeEach(() => {
    Object.assign(finto, { writes: [], offline: false, refuse: null });
    Object.assign(search, { query: "", state: "idle", results: [], error: "" });
    location.hash = "";
    shared.actionError = "";
    signIn();
});

/** Deezer answers when the test says so: the last script asked is completed. */
function slowDeezer() {
    const asked = [];
    document.head.appendChild = (script) => asked.push(new URL(script.src).searchParams.get("callback"));
    return (index, data) => window[asked[index]](data);
}

test("una ricerca lenta non riporta risultati dopo aver cancellato o cambiato il testo", async () => {
    const answer = slowDeezer();
    const type = (text) => { search.query = text; scheduleSearch(); };
    type("amy");
    await wait(400);
    type("");
    answer(0, { data: [{ id: 7, name: "Amy Lee" }] });
    await wait();
    assert.deepEqual([search.state, search.results.length], ["idle", 0]);

    type("amy");
    await wait(400);
    type("eminem");
    answer(1, { data: [{ id: 7, name: "Amy Lee" }] });
    await wait();
    assert.equal(search.state, "loading"); // not the results of the old name
    type("");
});

test("aprendo una ricerca nuova non compare la risposta di quella vecchia", async () => {
    const answer = slowDeezer();
    search.query = "amy";
    scheduleSearch();
    await wait(400);
    location.hash = "#/cerca?lista=controllare";
    listeners.hashchange();
    answer(0, { data: [{ id: 7, name: "Amy Lee" }] });
    await wait();
    assert.equal(search.state, "idle");
});

test("se le Novità non si cancellano, il motivo si legge nella pagina", async () => {
    location.hash = "#/novita";
    shared.novita = { state: "ok", list: [{ id: "9", titolo: "Nuova", artista: "Ava Max", notificata: stamp(1) }], error: "" };
    finto.refuse = { code: "unavailable" };
    await clearNovita();
    assert.match(page(), /Nessuna connessione/);
    assert.match(page(), /Nuova/); // still there
});

test("liste non lette: la pagina dell’artista non dice che l’artista non c’è", () => {
    location.hash = "#/artista/1";
    shared.artists = { state: "error", list: [], error: "Nessuna connessione: riprova quando sei online.", code: "unavailable" };
    render();
    assert.doesNotMatch(page(), /Non è nelle tue liste/);
    assert.match(page(), /Nessuna connessione/);
});

test("senza rete togliere un artista riporta alla lista", async () => {
    location.hash = "#/artista/1";
    finto.offline = true;
    artistAction({ dataset: { action: "remove", id: "1" } });
    await wait(20);
    assert.deepEqual(finto.writes, [["delete", "utenti/io/artisti/1"]]);
    assert.equal(location.hash, "#/");
});

test("con l’orologio del telefono indietro le Novità viste non restano contate", () => {
    shared.novita = { state: "ok", list: [{ id: "9", notificata: stamp(Date.now() + 5 * 60 * 1000) }], error: "" };
    assert.equal(unseenNovita(), 1);
    markNovitaSeen();
    assert.equal(unseenNovita(), 0);
});

test("fine della discografia: una sola uscita, e le saltate non contano come ascoltate", () => {
    const releases = [{ id: "5", title: "Uno", type: "single", date: "2020-01-01" }, { id: "6", title: "Due", type: "single", date: "2021-01-01" }];
    const finish = (count, fatte) => {
        discographies.set("1", { state: "ok", releases: releases.slice(0, count), savedAt: new Date().toISOString(), error: "" });
        return bookmarkSection({ ...AVA, lista: "recuperando", fatte });
    };
    assert.match(finish(1, { "single|uno": { s: "a", t: 1 } }), /Hai ascoltato l’unica uscita scelta\./);
    assert.match(finish(2, { "single|uno": { s: "a", t: 1 }, "single|due": { s: "s", t: 2 } }), /Ascoltate 1, saltate 1\./);
    assert.match(finish(2, { "single|uno": { s: "a", t: 1 }, "single|due": { s: "a", t: 2 } }), /Hai ascoltato tutte e 2 le uscite scelte\./);
});

test("cambiando account il messaggio della copia di quello prima se ne va", () => {
    Object.assign(backupStatus, { ok: true, message: "Copia salvata: 12 artisti" });
    signIn("altro");
    assert.equal(backupStatus.message, "");
});

test("due tocchi veloci su «Ascoltato» segnano una sola uscita", async () => {
    const releases = ["Uno", "Due", "Tre"].map((title, i) => ({ id: String(i + 5), title, type: "single", date: `202${i}-01-01` }));
    discographies.set("1", { state: "ok", releases, savedAt: new Date().toISOString(), error: "" });
    shared.artists.list = [{ ...AVA, lista: "recuperando" }];
    const tap = (key, action = "bm-listened") => bookmarkAction({ dataset: { action, id: "1", key } });
    tap("single|uno");
    await wait(100);
    tap("single|due"); // the button is already the one of the next release
    tap("single|due", "bm-skip");
    assert.equal(finto.writes.length, 1);
    await wait(500);
    tap("single|due");
    assert.equal(finto.writes.length, 2);
    await wait(500);
});

/** Lets the promises go on while the clock is held by the test. */
const promises = async () => { for (let i = 0; i < 5; i++) await new Promise((resolve) => { setImmediate(resolve); }); };
const WAITING = /Sei senza connessione: si salva da solo quando torna la rete/;

test("senza rete «Salva» dell’argomento ntfy dice che si salverà dopo", async (t) => {
    t.mock.timers.enable({ apis: ["setTimeout"] });
    location.hash = "#/impostazioni";
    shared.ntfyDraft = "cns-prova";
    finto.offline = true;
    ntfyAction("ntfy-save");
    await promises();
    assert.doesNotMatch(page(), WAITING); // not at once: usually the answer is quick
    t.mock.timers.tick(4000);
    assert.match(page(), WAITING);
    assert.deepEqual(finto.writes, [["set", "utenti/io", { ntfy: "cns-prova" }]]);
    shared.ntfyDraft = null;
});

test("con la rete «Salva» risponde e il messaggio di attesa non compare", async (t) => {
    t.mock.timers.enable({ apis: ["setTimeout"] });
    location.hash = "#/impostazioni";
    shared.ntfyDraft = "cns-prova";
    await ntfyAction("ntfy-save");
    t.mock.timers.tick(10000);
    assert.match(page(), /Salvato ✓/);
    assert.doesNotMatch(page(), WAITING);
});

test("senza rete «Ripristina» mette in coda tutta la copia e lo dice", async (t) => {
    t.mock.timers.enable({ apis: ["setTimeout"] });
    location.hash = "#/impostazioni";
    finto.offline = true;
    const artisti = Array.from({ length: 401 }, (_, i) => ({ id: String(i + 1), nome: `Artista ${i}`, lista: "archivio" }));
    const text = JSON.stringify({ formato: "cns-copia", versione: 1, artisti, impostazioni: { ntfy: "cns-prova" } });
    restoreBackup({ files: [{ text: async () => text }], value: "" });
    await promises();
    t.mock.timers.tick(1); // the window that asks
    await promises();
    // All of it is with Firestore, that keeps it: nothing waits for the first answer
    assert.deepEqual(finto.writes.map((w) => w[0]), ["batch", "batch", "set"]);
    t.mock.timers.tick(4000);
    assert.match(page(), WAITING);
});

test("un link breve di Deezer: il sito spiega cosa fare e non lo cerca come un nome", async () => {
    let asked = 0;
    document.head.appendChild = () => { asked += 1; };
    for (const link of ["https://link.deezer.com/s/31abc", "https://deezer.page.link/xyz"]) {
        search.query = link;
        scheduleSearch();
        await wait(400);
        assert.equal(search.state, "error");
        assert.match(search.error, /link brevi/);
    }
    assert.equal(asked, 0);
});

/** "Aggiungi una canzone" with this link; Deezer answers with ``track``. */
async function addSong(link, track) {
    document.head.appendChild = (script) => {
        const callback = new URL(script.src).searchParams.get("callback");
        setTimeout(() => window[callback]?.(track));
    };
    location.hash = "#/artista/1";
    typeSong("1", "hand", false);
    typeSong("1", "link", link);
    await compareAction({ dataset: { action: "compare-add", id: "1" } });
}
const HALO = { id: 77, title: "Halo", link: "https://www.deezer.com/track/77", release_date: "2015-03-02", artist: { id: 5, name: "Altro" },
    contributors: [{ id: 5, name: "Altro" }, { id: 1, name: "Ava Max" }], album: { id: 9, title: "Concerto" } };

test("«Aggiungi una canzone» salva la canzone del link nell’artista", async () => {
    await addSong("https://www.deezer.com/it/track/77", HALO);
    const [[kind, path, field, value]] = finto.writes;
    assert.deepEqual([kind, path, field.parts, value.s, value.canzone.titolo], ["update", "utenti/io/artisti/1", ["compare", "halo"], "c", "Halo"]);
    assert.match(page(), /Aggiunta: Halo/);
});

test("se la casella del link resta attiva (iPhone), il risultato si vede lo stesso", async () => {
    const box = byId("compare-link");
    Object.assign(box, { id: "compare-link", blur() { document.activeElement = null; } });
    document.activeElement = box;
    await addSong("https://www.deezer.com/it/track/77", HALO);
    document.activeElement = null;
    assert.match(page(), /Aggiunta: Halo/);
});

test("se Deezer non indica l’artista si chiede, e con «Aggiungi» la canzone si salva", async () => {
    await addSong("https://www.deezer.com/it/track/77", { ...HALO, contributors: undefined });
    assert.equal(finto.writes[0][3].canzone.titolo, "Halo");
});

test("«Aggiungi una canzone» spiega perché un link non va bene, senza salvare", async () => {
    for (const [link, message] of [["", /Incolla il link/], ["https://link.deezer.com/s/1", /link brevi/], ["https://www.deezer.com/it/album/9", /una canzone/]]) {
        await addSong(link, HALO);
        assert.match(page(), message);
    }
    await addSong("https://www.deezer.com/it/track/1", { error: { type: "DataException", message: "no data", code: 800 } });
    assert.match(page(), /Non trovo questa canzone/);
    shared.artists.list = [{ ...AVA, compare: { halo: { s: "c", t: 1, canzone: { titolo: "Halo" } } } }];
    await addSong("https://www.deezer.com/it/track/77", HALO);
    assert.match(page(), /C’è già/);
    assert.deepEqual(finto.writes, []);
});

test("gli avvisi facoltativi: spenti all'inizio, ognuno salva solo il suo campo", async () => {
    location.hash = "#/impostazioni";
    shared.userSettings = { state: "ok", data: { ntfy: "x", riepilogo: true }, error: "" };
    finto.writes.length = 0;
    render();
    assert.match(page(), /data-alert="riepilogo" checked/);
    assert.match(page(), /data-alert="dischi_altri">/);
    await saveAlert({ dataset: { alert: "dischi_altri" }, checked: true });
    assert.deepEqual(finto.writes, [["set", "utenti/io", { dischi_altri: true }]]);
});

test("«Da ascoltare»: si mette da parte, si apre la lista e si segna ascoltata", async () => {
    const uno = { id: "10", title: "Uno", type: "album", date: "2001-01-01", cover: "", link: "https://www.deezer.com/album/10" };
    discographies.set("1", { state: "ok", releases: [uno], savedAt: new Date().toISOString(), error: "", loading: false, failedAt: 0 });
    const key = "album|uno";
    await laterAction({ dataset: { action: "later-toggle", id: "1", key } });
    const [[, , field, value]] = finto.writes;
    assert.deepEqual([field.parts, value.titolo, value.tipo], [["ascoltare", key], "Uno", "album"]);
    shared.artists.list = [{ ...AVA, lista: "recuperando", ascoltare: { [key]: value, "album|due": { titolo: "<b>Due", tipo: "strano" }, "album|tre": 3 } }];
    location.hash = "#/recuperando";
    render();
    assert.match(page(), /Da ascoltare: 2 uscite/);
    location.hash = "#/ascoltare";
    render();
    assert.match(page(), /Uno/);
    assert.doesNotMatch(page(), /<b>Due/);
    finto.writes.length = 0;
    await laterAction({ dataset: { action: "later-heard", id: "1", key } });
    const parts = JSON.stringify(finto.writes);
    assert.match(parts, /ascoltare/);
    assert.match(parts, /"fatte"/);
    finto.writes.length = 0;
    await laterAction({ dataset: { action: "later-remove", id: "1", key: "album|due" } });
    assert.equal(finto.writes.length, 0); // a double tap: the row below is left alone
    await new Promise((r) => setTimeout(r, 520));
    shared.artists.list = [{ ...shared.artists.list[0], auto_sposta: true, fatte: { [key]: { s: "s", t: 1 } } }];
    await laterAction({ dataset: { action: "later-heard", id: "1", key } });
    assert.match(JSON.stringify(finto.writes), /"lista".*"controllare"/); // the last one: moved, as in the app
    shared.infoMessage = "";
    discographies.delete("1");
});

/** "Aggiungi una canzone", written by hand. */
async function writeSong(fields) {
    location.hash = "#/artista/1";
    await compareAction({ dataset: { action: "compare-way", id: "1", key: "mano" } });
    for (const [field, value] of Object.entries({ title: "", by: "", address: "", ...fields })) typeSong("1", field, value);
    await compareAction({ dataset: { action: "compare-add", id: "1" } });
}

test("una canzone scritta a mano si salva senza chiedere niente a Deezer", async () => {
    let asked = 0;
    document.head.appendChild = (script) => { if (script.src.includes("/track/")) asked += 1; };
    await writeSong({ title: " Medicine ", by: "Altro", address: "https://open.spotify.com/track/abc" });
    const [[, path, field, value]] = finto.writes;
    assert.deepEqual([path, field.parts, value.s, value.canzone.titolo, value.canzone.artisti, value.canzone.link],
        ["utenti/io/artisti/1", ["compare", "medicine"], "c", "Medicine", ["Altro", "Ava Max"], "https://open.spotify.com/track/abc"]);
    assert.match(page(), /Aggiunta: Medicine/);
    assert.doesNotMatch(page(), /value="Altro"/);
    assert.equal(asked, 0);
});

test("scritta a mano: titolo mancante, link sbagliato e canzone già presente non si salvano", async () => {
    await writeSong({ title: "  " });
    assert.match(page(), /Scrivi il titolo/);
    await writeSong({ title: "Medicine", address: "javascript:alert(1)" });
    assert.match(page(), /deve cominciare con https/);
    assert.match(page(), /value="Medicine"/);
    shared.artists.list = [{ ...AVA, compare: { medicine: { s: "a", t: 1, canzone: { titolo: "Medicine" } } } }];
    await writeSong({ title: "MEDICINE" });
    assert.match(page(), /C’è già: Medicine/);
    assert.deepEqual(finto.writes, []);
});

test("un titolo con codice HTML resta testo", async () => {
    await writeSong({ title: '"><img src=x onerror=alert(1)>', address: "no" });
    assert.doesNotMatch(page(), /<img src=x/);
});

test("ogni pagina in ogni stato, anche con dati mancanti o rovinati, senza errori né «undefined»", async () => {
    const hashes = ["#/", "#/recuperando", "#/novita", "#/impostazioni", "#/cerca?lista=recuperando", "#/artista/1", "#/artista/99", "#/artista/%", "#/boh"];
    // What the rules of Firestore let in: the name is always there, the marks can be anything
    const artists = [{ id: "1", nome: "Ava Max" }, { id: "1", nome: "Ava Max", fatte: { "single|uno": null, "single|due": 3 }, compare: { a: null } }];
    const news = [[], [{ id: "9", titolo: "Nuova", artista: "Ava Max" }], [{ id: "9", titolo: "Nuova", artista: "Ava Max", artista_id: "1", tipo: "strano", data: "ieri", copertina: 4, link: 5, notificata: "boh" }]];
    const discos = [undefined, { state: "error", releases: [], savedAt: null, error: "x", failedAt: Date.now() },
        { state: "ok", releases: [], savedAt: new Date().toISOString(), error: "" },
        { state: "ok", releases: [{ id: "5", title: "Uno", type: "single", date: "" }, { id: "6", title: "Uno (Remix)", type: "boh", date: "2020-01-01" }], savedAt: new Date().toISOString(), error: "" }];
    document.head.appendChild = () => {}; // Deezer does not answer
    const problems = new Set();
    for (const hash of hashes) for (const state of ["loading", "error", "ok"]) for (const lista of ["controllare", "recuperando", "archivio", undefined])
        for (const artist of artists) for (const list of news) for (const disco of discos) {
            location.hash = hash;
            shared.artists = { state, list: state === "ok" ? [{ ...artist, lista }] : [], error: "Errore" };
            shared.novita = { state, list: state === "ok" ? list : [], error: "Errore" };
            shared.anteprime = { state, list: state === "ok" ? list.map((n) => ({ ...n, data: "2999-01-01" })) : [], error: "Errore" };
            shared.github = { state, data: list.length ? {} : null, error: "Errore" };
            shared.userSettings = { state, data: {}, error: "Errore" };
            if (disco) discographies.set("1", disco); else discographies.delete("1");
            try {
                render();
                const bad = page().match(/.{0,60}(undefined|NaN|\[object|>null).{0,20}/);
                if (bad) problems.add(`${hash} ${lista}: ${bad[0]}`);
            } catch (err) {
                problems.add(`${hash} ${lista}: ${err.message} ${err.stack.split("\n")[1].replace(/.*web\//, "")}`);
            }
        }
    assert.deepEqual([...problems], []);
});
