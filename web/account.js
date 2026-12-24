// The account: welcome page, sign-in and out, deletion, and the data followed on Firebase.
import {
    deleteAccount, explainError, forgetEmail, signIn, signOutUser, watchAnteprime, watchArtists, watchDocument, watchNovita,
} from "./firebase.js";
import { ask, esc, icon, pageStatus, photo, vinyl } from "./ui.js";
import { account, backupStatus, shared } from "./stato.js";
import { currentView, render } from "./naviga.js";
import { markNovitaSeen } from "./novita.js";

export function pageWelcome() {
    if (account.state === "loading") return pageStatus({ title: "Controllo l’accesso…", detail: "Un momento.", disc: "spin" });
    if (account.state === "unavailable") {
        return pageStatus({ title: "Sei senza connessione", detail: "Riapri CNS quando sei online per accedere e vedere le tue liste.", disc: "red" });
    }
    return `<div class="status welcome">${vinyl()}<h1>Chi ni sindimu</h1>
        <p>Le uscite nuove degli artisti che segui e le discografie da recuperare, una uscita alla volta.</p>
        ${account.done ? `<p class="ok" role="status">${esc(account.done)}</p>` : ""}${account.error ? `<p class="error" role="alert">${esc(account.error)}</p>` : ""}
        <button class="btn primary add" data-action="sign-in"${account.busy ? " disabled" : ""}>${account.busy ? "Un momento…" : "Accedi con Google"}</button>
        <p>Le tue liste restano nel tuo spazio su Firebase. <a href="privacy.html">Privacy</a></p></div>`;
}

export function accountCard() {
    const u = account.user;
    const disabled = account.busy ? " disabled" : "";
    const code = u.uid.length > 9 ? `${u.uid.slice(0, 4)}…${u.uid.slice(-4)}` : u.uid;
    return `<div class="card"><div class="row">${photo("", u.name || u.email, "account")}<div class="grow"><b>${esc(u.name || u.email)}</b>
            <p class="muted" style="overflow-wrap:anywhere">${u.name && u.email ? `${esc(u.email)} · Google` : "Accesso con Google"}</p></div></div>
        <div class="uid">Codice utente <code>${esc(code)}</code>
            <button class="btn small" data-action="copy-uid">${icon(shared.copied ? "check" : "copy", 16)}${shared.copied ? "Copiato" : "Copia"}</button></div>
        ${account.error ? `<p class="error" role="alert">${esc(account.error)}</p>` : ""}
        <div class="pair"><button class="btn small" data-action="sign-out"${disabled}>Esci</button>
            <button class="btn small outline" data-action="delete-account"${disabled}>Elimina l’account</button></div></div>`;
}

/** Follow what belongs to the signed-in account (its artists, GitHub's status); stop when signing out. */
export function followAccount() {
    shared.stopWatching.forEach((stop) => stop());
    shared.stopWatching = [];
    const uid = account.user?.uid;
    if (uid !== shared.ntfyTest.uid) {
        shared.ntfyDraft = null;
        Object.assign(backupStatus, { ok: true, message: "" }); // it was about the other account
        shared.ntfyTest = { uid, state: "", message: "" };
        const box = document.getElementById("ntfy-topic");
        if (box) {
            box.value = "";
            box.blur(); // render normally keeps a focused input in place
        }
    }
    const session = shared.ntfyTest;
    shared.github = { state: uid ? "loading" : "idle", data: null, error: "" };
    shared.artists = { state: uid ? "loading" : "idle", list: [], error: "" };
    shared.userSettings = { state: uid ? "loading" : "idle", data: {}, error: "" };
    shared.novita = { state: uid ? "loading" : "idle", list: [], error: "" };
    shared.anteprime = { state: uid ? "loading" : "idle", list: [], error: "" };
    if (!uid) return;
    shared.stopWatching.push(watchDocument(`utenti/${uid}`,
        (data) => {
            if (session !== shared.ntfyTest) return;
            shared.userSettings = { state: "ok", data: data || {}, error: "" };
            // The old versions saved the e-mail here, for the list of invited people: not needed any more
            if ("email" in shared.userSettings.data) forgetEmail(uid).catch(() => { /* next time */ });
            render();
        },
        (err) => { if (session !== shared.ntfyTest) return; shared.userSettings = { state: "error", data: {}, error: explainError(err) }; render(); }));
    shared.stopWatching.push(watchAnteprime(uid,
        (list) => { shared.anteprime = { state: "ok", list, error: "" }; render(); },
        (err) => { shared.anteprime = { state: "error", list: [], error: explainError(err) }; render(); }));
    shared.stopWatching.push(watchNovita(uid,
        (list) => { shared.novita = { state: "ok", list, error: "" }; if (currentView().key === "novita") markNovitaSeen(); render(); },
        (err) => { shared.novita = { state: "error", list: [], error: explainError(err) }; render(); }));
    shared.stopWatching.push(watchDocument("stato/github",
        (data) => { shared.github = { state: "ok", data, error: "" }; render(); },
        (err) => { shared.github = { state: "error", data: null, error: explainError(err) }; render(); }));
    shared.stopWatching.push(watchArtists(uid,
        (list) => { shared.artists = { state: "ok", list, error: "" }; render(); },
        (err) => { shared.artists = { state: "error", list: [], error: explainError(err), code: err?.code || "" }; render(); }));
}

export async function accountAction(action) {
    account.error = "";
    account.done = "";
    if (action === "copy-uid") {
        try {
            await navigator.clipboard.writeText(account.user.uid);
            shared.copied = true;
            setTimeout(() => { shared.copied = false; render(); }, 2000);
        } catch {
            account.error = `Non riesco a copiare. Il codice è ${account.user.uid}`;
        }
        render();
        return;
    }
    if (action === "delete-account" && !(await ask({ title: "Eliminare l’account?", confirm: "Elimina", danger: true, glyph: "remove",
        text: "Cancello da Firebase i tuoi artisti con note e segnalibri, le Novità, le uscite in arrivo, i telefoni per le notifiche e l’account, anche per l’app Android. Per sicurezza Google ti chiede di confermare chi sei.",
        warning: "Non si può annullare: prima, se vuoi, scarica la copia di sicurezza." }))) return;
    if (action === "sign-out" && !(await ask({ title: "Uscire dall’account?", confirm: "Esci",
        text: "I tuoi artisti restano salvati nell’account: li ritrovi quando rientri." }))) return;
    account.busy = true;
    let deleted = false;
    render();
    try {
        if (action === "delete-account") {
            shared.stopWatching.forEach((stop) => stop()); // no more listening to what is being deleted
            shared.stopWatching = [];
            await deleteAccount();
            deleted = true;
        } else {
            await (action === "sign-in" ? signIn() : signOutUser());
        }
    } catch (err) {
        if (action === "delete-account" && account.user) followAccount(); // nothing (or not all) deleted: listen again
        account.error = explainError(err);
    }
    account.busy = false;
    if (deleted) account.done = "Account eliminato.";
    render();
}
