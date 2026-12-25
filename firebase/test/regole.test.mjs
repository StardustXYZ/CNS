// Firestore rules, tested on the local emulator (project "demo-cns": never the real data).
// Run with: npm test (inside the firebase folder; needs Java for the emulator).
import { readFileSync } from "node:fs";
import { after, before, beforeEach, test } from "node:test";
import { assertFails, assertSucceeds, initializeTestEnvironment } from "@firebase/rules-unit-testing";
import { FieldPath, deleteField, collection, deleteDoc, doc, getDoc, getDocs, serverTimestamp, setDoc, updateDoc } from "firebase/firestore";

let env;

before(async () => {
    env = await initializeTestEnvironment({
        projectId: "demo-cns",
        firestore: { rules: readFileSync(new URL("../firestore.rules", import.meta.url), "utf8") },
    });
});
after(() => env.cleanup());
beforeEach(async () => {
    await env.clearFirestore();
});

/** A signed-in Google account: its e-mail is "<uid>@example.com" (verified, as with Google). */
const as = (uid, email = `${uid}@example.com`, verified = true) =>
    env.authenticatedContext(uid, { email, email_verified: verified }).firestore();
const anonymous = () => env.unauthenticatedContext().firestore();
const AVA = { nome: "Ava Max", lista: "controllare", nota: "", foto: "https://cdn/ava.jpg", fan: 1235611 };

/** A document written by GitHub (the service account skips the rules). */
async function seed(path, data) {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), path), data));
}

test("ognuno legge e scrive i suoi artisti", async () => {
    const db = as("vincenzo");
    await assertSucceeds(setDoc(doc(db, "utenti/vincenzo/artisti/12948083"), AVA));
    await assertSucceeds(getDoc(doc(db, "utenti/vincenzo/artisti/12948083")));
    await assertSucceeds(getDocs(collection(db, "utenti/vincenzo/artisti")));
    await assertSucceeds(updateDoc(doc(db, "utenti/vincenzo/artisti/12948083"), { lista: "recuperando", nota: "dal primo album" }));
    await assertSucceeds(deleteDoc(doc(db, "utenti/vincenzo/artisti/12948083")));
});

test("ognuno legge e scrive le sue impostazioni", async () => {
    await assertSucceeds(setDoc(doc(as("vincenzo"), "utenti/vincenzo"), { ntfy: "argomento" }));
    await assertSucceeds(getDoc(doc(as("vincenzo"), "utenti/vincenzo")));
});

test("nessuno vede o cambia le liste di un altro", async () => {
    await seed("utenti/vincenzo/artisti/12948083", AVA);
    const friend = as("amico");
    await assertFails(getDoc(doc(friend, "utenti/vincenzo/artisti/12948083")));
    await assertFails(getDocs(collection(friend, "utenti/vincenzo/artisti")));
    await assertFails(setDoc(doc(friend, "utenti/vincenzo/artisti/1"), AVA));
    await assertFails(deleteDoc(doc(friend, "utenti/vincenzo/artisti/12948083")));
    await assertFails(getDoc(doc(friend, "utenti/vincenzo")));
});

test("chi non ha fatto l'accesso non vede niente", async () => {
    await seed("utenti/vincenzo/artisti/12948083", AVA);
    await seed("stato/github", { ultimo_contatto: new Date() });
    await assertFails(getDoc(doc(anonymous(), "utenti/vincenzo/artisti/12948083")));
    await assertFails(getDoc(doc(anonymous(), "stato/github")));
});

test("lo stato di GitHub si legge con l'accesso ma non si scrive dall'app", async () => {
    await seed("stato/github", { ultimo_contatto: new Date() });
    await assertSucceeds(getDoc(doc(as("vincenzo"), "stato/github")));
    await assertFails(setDoc(doc(as("vincenzo"), "stato/github"), { ultimo_contatto: new Date() }));
});

test("un artista deve avere nome, lista valida e codice Deezer numerico", async () => {
    const db = as("vincenzo");
    await assertFails(setDoc(doc(db, "utenti/vincenzo/artisti/12948083"), { ...AVA, lista: "boh" }));
    await assertFails(setDoc(doc(db, "utenti/vincenzo/artisti/12948083"), { ...AVA, nome: "" }));
    await assertFails(setDoc(doc(db, "utenti/vincenzo/artisti/12948083"), { lista: "controllare" }));
    await assertFails(setDoc(doc(db, "utenti/vincenzo/artisti/ava-max"), AVA));
    await assertFails(setDoc(doc(db, "utenti/vincenzo/artisti/12948083"), { ...AVA, nota: "x".repeat(501) }));
    await assertSucceeds(setDoc(doc(db, "utenti/vincenzo/artisti/12948083"), { nome: "Ava Max", lista: "archivio" }));
});

test("le raccolte non previste sono chiuse a tutti", async () => {
    await assertFails(setDoc(doc(as("vincenzo"), "utenti/vincenzo/altro/1"), { x: 1 }));
    await assertFails(setDoc(doc(as("vincenzo"), "qualcosa/1"), { x: 1 }));
});

test("l'argomento ntfy si salva solo se è un nome valido", async () => {
    const db = as("vincenzo");
    await assertSucceeds(setDoc(doc(db, "utenti/vincenzo"), { ntfy: "cns-AbC_123-xyz" }));
    await assertSucceeds(setDoc(doc(db, "utenti/vincenzo"), { ntfy: "" }));
    await assertSucceeds(setDoc(doc(db, "utenti/vincenzo"), { riepilogo: true, dischi_altri: true }, { merge: true }));
    await assertFails(setDoc(doc(db, "utenti/vincenzo"), { dischi_altri: 1 }));
    await assertFails(getDoc(doc(db, "compare_nuove/15741")));
    await assertFails(setDoc(doc(db, "utenti/vincenzo"), { riepilogo: "sì" }));
    await assertFails(setDoc(doc(db, "utenti/vincenzo/riepiloghi/ultimo"), { venerdi: "2026-12-25" }));
    await assertFails(setDoc(doc(db, "utenti/vincenzo"), { ntfy: "https://ntfy.sh/cns" }));
    await assertFails(setDoc(doc(db, "utenti/vincenzo"), { ntfy: "con spazi" }));
    await assertFails(setDoc(doc(db, "utenti/vincenzo"), { ntfy: "x".repeat(65) }));
    await assertFails(setDoc(doc(as("amico"), "utenti/vincenzo"), { ntfy: "rubato" }));
});

test("le Novità le scrive solo GitHub: si leggono e si cancellano, non si scrivono", async () => {
    await seed("utenti/vincenzo/novita/1139685681", { titolo: "Christmas Wonderland" });
    const db = as("vincenzo");
    await assertSucceeds(getDoc(doc(db, "utenti/vincenzo/novita/1139685681")));
    await assertSucceeds(getDocs(collection(db, "utenti/vincenzo/novita")));
    await assertFails(setDoc(doc(db, "utenti/vincenzo/novita/1"), { titolo: "Falsa" }));
    await assertFails(getDocs(collection(as("amico"), "utenti/vincenzo/novita")));
    await assertSucceeds(deleteDoc(doc(db, "utenti/vincenzo/novita/1139685681")));
});

test("le uscite già viste (visti) restano chiuse all'app", async () => {
    await seed("visti/12948083", { ids: ["1"] });
    await assertFails(getDoc(doc(as("vincenzo"), "visti/12948083")));
    await assertFails(setDoc(doc(as("vincenzo"), "visti/12948083"), { ids: [] }));
});

test("le uscite in arrivo le scrive solo GitHub: si leggono, non si scrivono, gli altri non le vedono", async () => {
    await seed("utenti/vincenzo/anteprime/950", { titolo: "Nuovo Album", data: "2026-12-04" });
    const db = as("vincenzo");
    await assertSucceeds(getDocs(collection(db, "utenti/vincenzo/anteprime")));
    await assertFails(setDoc(doc(db, "utenti/vincenzo/anteprime/951"), { titolo: "Falsa" }));
    await assertFails(getDocs(collection(as("amico"), "utenti/vincenzo/anteprime")));
});

// ---- Telefoni per le notifiche dell'app Android (Fase 8.7) ----

test("ognuno registra e toglie i suoi telefoni, gli altri no", async () => {
    const db = as("vincenzo");
    const phone = doc(db, "utenti/vincenzo/telefoni/abcdefgh12345678");
    await assertSucceeds(setDoc(phone, { token: "token-di-prova", aggiornato: serverTimestamp() }));
    await assertSucceeds(getDocs(collection(db, "utenti/vincenzo/telefoni")));
    await assertFails(getDocs(collection(as("amico"), "utenti/vincenzo/telefoni")));
    await assertFails(setDoc(doc(as("amico"), "utenti/vincenzo/telefoni/abcdefgh12345678"), { token: "rubato" }));
    await assertSucceeds(deleteDoc(phone));
});

test("un telefono ha solo il token (non vuoto) e la data, con un nome valido", async () => {
    const db = as("vincenzo");
    await assertFails(setDoc(doc(db, "utenti/vincenzo/telefoni/corto"), { token: "t" }));
    await assertFails(setDoc(doc(db, "utenti/vincenzo/telefoni/abcdefgh12345678"), { token: "" }));
    await assertFails(setDoc(doc(db, "utenti/vincenzo/telefoni/abcdefgh12345678"), { token: "t", altro: 1 }));
    await assertFails(setDoc(doc(db, "utenti/vincenzo/telefoni/abcdefgh12345678"), { token: "t", aggiornato: "ieri" }));
    await assertFails(setDoc(doc(as("estraneo", "estraneo@example.com", false), "utenti/estraneo/telefoni/abcdefgh12345678"), { token: "t" }));
});

// ---- Account aperti a tutti, con l'email verificata ----

test("chiunque abbia l'email verificata usa la sua cartella, anche se è nuovo", async () => {
    const db = as("nuovo", "Nuovo@Example.com");
    await assertSucceeds(setDoc(doc(db, "utenti/nuovo/artisti/12948083"), AVA));
    await assertSucceeds(getDocs(collection(db, "utenti/nuovo/artisti")));
    await assertSucceeds(setDoc(doc(db, "utenti/nuovo"), { ntfy: "argomento" }));
    await seed("stato/github", { ultimo_contatto: new Date() });
    await assertSucceeds(getDoc(doc(db, "stato/github")));
});

test("un account con l'email non verificata non entra da nessuna parte", async () => {
    const db = as("nuovo", "nuovo@example.com", false);
    await assertFails(setDoc(doc(db, "utenti/nuovo/artisti/12948083"), AVA));
    await assertFails(getDocs(collection(db, "utenti/nuovo/artisti")));
    await assertFails(setDoc(doc(db, "utenti/nuovo"), { ntfy: "argomento" }));
    await seed("stato/github", { ultimo_contatto: new Date() });
    await assertFails(getDoc(doc(db, "stato/github")));
});

test("la vecchia lista degli ammessi è chiusa a tutti", async () => {
    await seed("config/ammessi", { admin: "vincenzo", email: ["amico@example.com"] });
    await assertFails(getDoc(doc(as("vincenzo"), "config/ammessi")));
    await assertFails(updateDoc(doc(as("vincenzo"), "config/ammessi"), { email: [] }));
    await assertFails(setDoc(doc(as("nuovo"), "config/ammessi"), { admin: "nuovo" }));
});

test("le impostazioni tengono solo ntfy e la vecchia email, che si può togliere", async () => {
    const db = as("vincenzo");
    await seed("utenti/vincenzo", { ntfy: "argomento", email: "vincenzo@example.com" });
    await assertSucceeds(setDoc(doc(db, "utenti/vincenzo"), { ntfy: "altro" }, { merge: true }));
    await assertSucceeds(setDoc(doc(db, "utenti/vincenzo"), { ntfy: "altro" }));  // without the e-mail
    await assertFails(setDoc(doc(db, "utenti/vincenzo"), { ntfy: "altro", foto: "x" }));
});

test("chi elimina l'account cancella tutta la sua cartella", async () => {
    await seed("utenti/vincenzo", { ntfy: "argomento" });
    await seed("utenti/vincenzo/artisti/12948083", AVA);
    await seed("utenti/vincenzo/novita/1", { titolo: "x" });
    await seed("utenti/vincenzo/anteprime/2", { titolo: "y" });
    await seed("utenti/vincenzo/telefoni/telefono-di-prova", { token: "t" });
    const db = as("vincenzo");
    for (const path of ["utenti/vincenzo/artisti/12948083", "utenti/vincenzo/novita/1",
        "utenti/vincenzo/anteprime/2", "utenti/vincenzo/telefoni/telefono-di-prova", "utenti/vincenzo"]) {
        await assertSucceeds(deleteDoc(doc(db, path)));
    }
});

// ---- "Compare in" (Fase 12) ----

test("le canzoni di «Compare in» si aprono un artista alla volta e le scrive solo GitHub", async () => {
    await seed("compare/15741", { canzoni: [] });
    const db = as("vincenzo");
    await assertSucceeds(getDoc(doc(db, "compare/15741")));
    await assertSucceeds(getDoc(doc(db, "compare/999"))); // not searched yet
    await assertFails(getDocs(collection(db, "compare"))); // the list would tell what others follow
    await assertFails(setDoc(doc(db, "compare/1"), { canzoni: [] }));
    await assertFails(updateDoc(doc(db, "compare/15741"), { canzoni: ["falsa"] }));
    await assertFails(deleteDoc(doc(db, "compare/15741")));
    await assertFails(getDoc(doc(anonymous(), "compare/15741")));
    await assertFails(getDoc(doc(as("nuovo", "nuovo@example.com", false), "compare/15741")));
    await seed("config/compare_in", { prossima: {} });
    await assertFails(getDoc(doc(db, "config/compare_in")));
});

test("la scelta su una canzone di «Compare in» si salva, si cambia e si toglie", async () => {
    const ref = doc(as("vincenzo"), "utenti/vincenzo/artisti/15741");
    await setDoc(ref, { nome: "Amy Lee", lista: "recuperando" });
    const song = new FieldPath("compare", "break in");
    await assertSucceeds(updateDoc(ref, song, { s: "n", t: 1 }));
    await assertSucceeds(updateDoc(ref, song, { s: "c", t: 2 }));
    await assertSucceeds(updateDoc(ref, song, deleteField()));
    await assertFails(updateDoc(doc(as("amico"), "utenti/vincenzo/artisti/15741"), song, { s: "n", t: 1 }));
});

// ---- What an artist document may hold: only the fields the apps write, of the right kind and size ----

/** An artist as the two apps save it, with every field they know. */
const FULL_ARTIST = {
    ...AVA, aggiunto: serverTimestamp(), link: "https://www.deezer.com/artist/12948083",
    fatte: { "single|sweet but psycho": { s: "a", t: 1763000000000 } },
    canzoni: { "album|heaven hell": { "enemy": 1763000000001 } },
    tipi_recupero: ["album", "single"], tipi_avviso: ["album", "ep", "single", "featuring"],
    auto_sposta: true, fine_tenuta: false,
};
const artistDoc = (db, id = "12948083") => doc(db, `utenti/vincenzo/artisti/${id}`);

test("un artista come lo salvano le due app, con tutti i suoi campi, è accettato", async () => {
    const db = as("vincenzo");
    await assertSucceeds(setDoc(artistDoc(db), FULL_ARTIST));
    await assertSucceeds(updateDoc(artistDoc(db), { fatte: { "album|x": { s: "s", t: 1 } }, canzoni: {}, fine_tenuta: true }));
    await assertSucceeds(updateDoc(artistDoc(db), { ascoltare: { "album|x": { t: 1, titolo: "X" } }, voti: { "album|x": { v: 4, nota: "", t: 1 } } }));
});

test("un artista non può avere campi che le app non scrivono", async () => {
    const db = as("vincenzo");
    await assertFails(setDoc(artistDoc(db), { ...AVA, extra: "x" }));
    await assertSucceeds(setDoc(artistDoc(db), AVA));
    await assertFails(updateDoc(artistDoc(db), { extra: "x" }));
    await assertFails(updateDoc(artistDoc(db), { "fatte.a": { s: "a", t: 1 }, altro: 1 }));
});

test("i campi di un artista hanno il tipo e la misura giusti", async () => {
    const db = as("vincenzo");
    const bad = [
        { foto: 12 }, { foto: "x".repeat(501) }, { link: { a: 1 } }, { link: "x".repeat(501) },
        { fan: "tanti" }, { aggiunto: "ieri" },
        { fatte: "tutte" }, { fatte: Object.fromEntries(Array.from({ length: 2001 }, (_, i) => [`k${i}`, { s: "a", t: i }])) },
        { ascoltare: [] }, { voti: "x" }, { voti: Object.fromEntries(Array.from({ length: 2001 }, (_, i) => [`k${i}`, {}])) },
        { canzoni: [] }, { canzoni: Object.fromEntries(Array.from({ length: 2001 }, (_, i) => [`k${i}`, {}])) },
        { compare: [] }, { compare: Object.fromEntries(Array.from({ length: 2001 }, (_, i) => [`k${i}`, {}])) },
        { tipi_recupero: "album" }, { tipi_recupero: Array(11).fill("album") },
        { tipi_avviso: "album" }, { tipi_avviso: Array(11).fill("album") },
        { auto_sposta: "si" }, { fine_tenuta: 1 },
    ];
    for (const extra of bad) {
        await assertFails(setDoc(artistDoc(db), { ...AVA, ...extra }), JSON.stringify(extra).slice(0, 60));
    }
    await assertSucceeds(setDoc(artistDoc(db), { ...AVA, foto: "", link: "", fan: 0 })); // empty is fine
});

test("singoli segni e canzoni con caratteri speciali", async () => {
    const ref = artistDoc(as("vincenzo"));
    await setDoc(ref, FULL_ARTIST);
    const album = new FieldPath("fatte", "album|a.b/[c]");
    const song = new FieldPath("canzoni", "album|a.b/[c]", "a.b~*");
    await assertSucceeds(updateDoc(ref, album, { s: "a", t: 1 }, song, 1));
    await assertSucceeds(updateDoc(ref, album, deleteField(), song, deleteField()));
});
