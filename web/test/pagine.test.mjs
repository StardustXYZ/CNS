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
const { bookmarkSection } = await import("../recupero.js");
const { discographies } = await import("../stato.js");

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
