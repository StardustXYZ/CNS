import { artistChanges } from "./segnalibro.js";

// Firebase for CNS: Google sign-in and Firestore.
// The SDK is loaded when needed from Google's servers (the service worker keeps a copy for
// offline use): if it cannot be loaded, the app still opens and just says so.
// The configuration below is public by design: the data is protected by the rules in
// firebase/firestore.rules, which let every account into its own data only.

const SDK = "https://www.gstatic.com/firebasejs/13.1.0";
const CONFIG = {
    apiKey: "AIzaSyD89BjWgi1hN7n0xfYn7PWe2IZYjMuyrSY",
    authDomain: "cns-chi-ni-sindimu.firebaseapp.com",
    projectId: "cns-chi-ni-sindimu",
    storageBucket: "cns-chi-ni-sindimu.firebasestorage.app",
    messagingSenderId: "1028113740311",
    appId: "1:1028113740311:web:1baa676d710412e7a52252",
};
// On this PC with "?emulatore" in the address, the local emulators instead of the real Firebase
const USE_EMULATORS = ["localhost", "127.0.0.1"].includes(location.hostname) && new URLSearchParams(location.search).has("emulatore");

let sdk = null; // { auth, db, modules }

/** Load the SDK and start Firebase; ``onUser`` is called with the signed-in user (or null) at every change. */
export async function startFirebase(onUser) {
    const [appMod, authMod, storeMod] = await Promise.all([
        import(`${SDK}/firebase-app.js`),
        import(`${SDK}/firebase-auth.js`),
        import(`${SDK}/firebase-firestore.js`),
    ]);
    const app = appMod.initializeApp(USE_EMULATORS ? { ...CONFIG, projectId: "demo-cns", apiKey: "demo" } : CONFIG);
    const auth = authMod.getAuth(app);
    auth.languageCode = "it";
    // The lists stay on the phone too, so the app shows them without connection
    const db = USE_EMULATORS
        ? storeMod.getFirestore(app)
        : storeMod.initializeFirestore(app, { localCache: storeMod.persistentLocalCache({ tabManager: storeMod.persistentMultipleTabManager() }) });
    if (USE_EMULATORS) {
        authMod.connectAuthEmulator(auth, "http://localhost:9099", { disableWarnings: true });
        storeMod.connectFirestoreEmulator(db, "localhost", 8181);
    }
    sdk = { auth, db, authMod, storeMod };
    authMod.onAuthStateChanged(auth, (user) => onUser(user ? {
        uid: user.uid, name: user.displayName || "", email: user.email || "", photo: user.photoURL || "",
    } : null));
}

/** Google sign-in in a popup (redirects break when the sign-in page is on another site). */
export async function signIn() {
    const { auth, authMod } = sdk;
    const provider = new authMod.GoogleAuthProvider();
    provider.setCustomParameters({ prompt: "select_account" });
    await authMod.signInWithPopup(auth, provider);
}

export async function signOutUser() {
    await sdk.authMod.signOut(sdk.auth);
}

/** Follow a document: ``onData(fields | null)`` at every change, ``onError(error)`` if refused. Returns a stop function. */
export function watchDocument(path, onData, onError) {
    const { db, storeMod } = sdk;
    return storeMod.onSnapshot(storeMod.doc(db, path), (snap) => onData(snap.exists() ? snap.data() : null), onError);
}

/** The songs of an artist on other people's records (written by GitHub), or null if not searched yet. */
export async function readCompareIn(id) {
    const { db, storeMod } = sdk;
    const snap = await storeMod.getDoc(storeMod.doc(db, `compare/${id}`));
    return snap.exists() ? snap.data() : null;
}

// ------------------------------------------------------------------ backup

/** Write back the artists of a backup (each one replaces the saved artist with the same code). All the
 * pieces are given to Firestore at once: without connection it keeps them and sends them later. */
export async function restoreArtists(uid, artists) {
    const { db, storeMod } = sdk;
    const pieces = [];
    for (let i = 0; i < artists.length; i += 400) { // Firestore takes up to 500 writes at once
        const batch = storeMod.writeBatch(db);
        for (const { id, ...fields } of artists.slice(i, i + 400)) {
            batch.set(storeMod.doc(db, `utenti/${uid}/artisti/${id}`), fields);
        }
        pieces.push(batch.commit());
    }
    await Promise.all(pieces);
}

// ------------------------------------------------------------------ deleting the account

/**
 * "Elimina l'account": first Google's window again (Firebase deletes an account only after a
 * recent sign-in, and so nothing is deleted if it is closed), then the data in Firestore
 * (artists, Novità, In arrivo, phones, settings) and the account itself. What could not be
 * deleted is removed by the check on GitHub within a few hours.
 */
export async function deleteAccount() {
    const { auth, db, authMod, storeMod } = sdk;
    const user = auth.currentUser;
    if (!user) return;
    const provider = new authMod.GoogleAuthProvider();
    provider.setCustomParameters({ prompt: "select_account" });
    await authMod.reauthenticateWithPopup(user, provider);
    for (const name of ["artisti", "novita", "anteprime", "telefoni"]) {
        const snap = await storeMod.getDocs(storeMod.collection(db, `utenti/${user.uid}/${name}`));
        for (let i = 0; i < snap.docs.length; i += 400) { // Firestore takes up to 500 writes at once
            const batch = storeMod.writeBatch(db);
            snap.docs.slice(i, i + 400).forEach((d) => batch.delete(d.ref));
            await batch.commit();
        }
    }
    await storeMod.deleteDoc(storeMod.doc(db, `utenti/${user.uid}`));
    await authMod.deleteUser(user);
}

/** Take away the e-mail the old versions saved in the settings (for the list of invited people). */
export async function forgetEmail(uid) {
    const { db, storeMod } = sdk;
    await storeMod.updateDoc(storeMod.doc(db, `utenti/${uid}`), { email: storeMod.deleteField() });
}

// ------------------------------------------------------------------ settings and Novità

/** Save the account's settings (e.g. {ntfy: "topic"}), keeping the other fields. */
export async function saveSettings(uid, fields) {
    const { db, storeMod } = sdk;
    await storeMod.setDoc(storeMod.doc(db, `utenti/${uid}`), fields, { merge: true });
}

const NOVITA_SHOWN = 200; // the most recent ones are enough for the page

/** Follow the account's Novità (written by GitHub), newest first. */
export function watchNovita(uid, onData, onError) {
    const { db, storeMod } = sdk;
    const q = storeMod.query(storeMod.collection(db, `utenti/${uid}/novita`),
        storeMod.orderBy("notificata", "desc"), storeMod.limit(NOVITA_SHOWN));
    return storeMod.onSnapshot(q, (snap) => onData(snap.docs.map((d) => ({ id: d.id, ...d.data() }))), onError);
}

/** Follow the account's announced releases ("In arrivo", written by GitHub). */
export function watchAnteprime(uid, onData, onError) {
    const { db, storeMod } = sdk;
    return storeMod.onSnapshot(storeMod.collection(db, `utenti/${uid}/anteprime`),
        (snap) => onData(snap.docs.map((d) => ({ id: d.id, ...d.data() }))), onError);
}

export async function removeNovita(uid, ids) {
    const { db, storeMod } = sdk;
    await Promise.all(ids.map((id) => storeMod.deleteDoc(storeMod.doc(db, `utenti/${uid}/novita/${id}`))));
}

// ------------------------------------------------------------------ artists (utenti/{uid}/artisti/{Deezer id})

const artistsPath = (uid) => `utenti/${uid}/artisti`;

/** Follow the account's artists: ``onData([{id, nome, lista, …}])`` at every change. Returns a stop function. */
export function watchArtists(uid, onData, onError) {
    const { db, storeMod } = sdk;
    return storeMod.onSnapshot(storeMod.collection(db, artistsPath(uid)),
        (snap) => onData(snap.docs.map((d) => ({ id: d.id, ...d.data() }))), onError);
}

/** Add an artist found on Deezer to a list (or move it there if it is already saved). */
export async function addArtist(uid, artist, lista) {
    const { db, storeMod } = sdk;
    await storeMod.setDoc(storeMod.doc(db, artistsPath(uid), artist.id), {
        nome: artist.name,
        foto: artist.picture || "",
        link: artist.link || "",
        fan: artist.fans || 0,
        lista,
        nota: "",
        aggiunto: storeMod.serverTimestamp(),
    }, { merge: true });
}

/** Change some fields of a saved artist (list, note); ``before`` is needed to save fatte and canzoni key by key. */
export async function updateArtist(uid, id, fields, before) {
    const { db, storeMod } = sdk;
    const args = artistChanges(storeMod, fields, before);
    if (args.length) await storeMod.updateDoc(storeMod.doc(db, artistsPath(uid), id), ...args);
}

export async function removeArtist(uid, id) {
    const { db, storeMod } = sdk;
    await storeMod.deleteDoc(storeMod.doc(db, artistsPath(uid), id));
}

/** Firebase's error codes as a sentence in Italian. */
export function explainError(err) {
    const code = err?.code || "";
    if (code === "permission-denied") {
        return "Accesso negato da Firebase: le regole di accesso non fanno entrare questo account. Esci e rientra; se succede ancora, scrivi a chi gestisce CNS.";
    }
    if (code === "auth/popup-blocked") return "Il browser ha bloccato la finestra di accesso: consenti i popup e riprova.";
    if (code === "auth/popup-closed-by-user" || code === "auth/cancelled-popup-request") return "Annullato: non è cambiato niente.";
    if (code === "auth/user-mismatch") return "Hai scelto un altro account Google: scegli quello con cui sei entrato.";
    if (code === "auth/unauthorized-domain") return "Questo indirizzo non è tra i domini autorizzati di Firebase.";
    if (code === "auth/network-request-failed" || code === "unavailable") return "Nessuna connessione: riprova quando sei online.";
    return `Errore di Firebase (${code || err?.message || "sconosciuto"}).`;
}
