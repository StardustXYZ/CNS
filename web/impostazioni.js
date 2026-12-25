// The Impostazioni page: ntfy notifications, backup file and app version.
import { explainError, restoreArtists, saveSettings } from "./firebase.js";
import { backupFileName, buildBackup, parseBackup } from "./copia.js";
import { ask, dayOf, esc, icon } from "./ui.js";
import { account, backupStatus, shared, TOPIC_PATTERN } from "./stato.js";
import { header, notAllowed, notices, pad, plural, tellIfSlow, WAITING } from "./comuni.js";
import { render } from "./naviga.js";
import { accountCard } from "./account.js";

function buildLabel() {
    if (shared.build.startsWith("__")) return "versione di prova (non pubblicata)";
    const when = new Date(shared.build);
    if (Number.isNaN(when.getTime())) return `versione ${shared.build}`;
    return `versione del ${pad(when.getDate())}/${pad(when.getMonth() + 1)}/${when.getFullYear()} ${pad(when.getHours())}:${pad(when.getMinutes())}`;
}

function ntfyCard() {
    const saved = shared.userSettings.data.ntfy || "";
    const topic = shared.ntfyDraft ?? saved;
    const status = { sending: `<p class="muted">Invio…</p>`, waiting: `<p class="muted" role="status">${WAITING}</p>`, ok: `<p class="ok" role="status">${esc(shared.ntfyTest.message)}</p>`,
        error: `<p class="error" role="alert">${esc(shared.ntfyTest.message)}</p>` }[shared.ntfyTest.state] || "";
    return `<div class="card">
        <p>Dal web arrivano con l’app ntfy. Scegli un argomento difficile da indovinare e usa lo stesso nell’app ntfy.</p>
        <div class="section"><label class="muted" for="ntfy-topic">Argomento ntfy</label>
        <input type="text" id="ntfy-topic" value="${esc(topic)}" placeholder="ad esempio cns-x7Kp2…" autocomplete="off" autocapitalize="off" spellcheck="false" maxlength="64"></div>
        <div class="pair"><button class="btn small primary" data-action="ntfy-save">Salva</button>
            <button class="btn small" data-action="ntfy-test"${TOPIC_PATTERN.test(saved) && topic === saved ? "" : " disabled"}>Manda una prova</button></div>${status}
        <p class="faint">Con l’app Android non serve: le notifiche arrivano direttamente. Di notte, dalle 23 alle 8, arrivano senza suono.</p>
        ${alertSwitch("riepilogo", "Riepilogo del venerdì: le uscite della settimana e quelle in arrivo")}
        ${alertSwitch("dischi_altri", "Canzoni sui dischi di altri: quando un artista di Controllare canta sul disco di un altro (può arrivare fino a due settimane dopo)")}</div>`;
}

/** An alert that is off until it is turned on; ``field`` is its name in the account's settings. */
const alertSwitch = (field, label) => `<label class="switch"><span>${label}</span>
    <input type="checkbox" role="switch" data-alert="${field}"${shared.userSettings.data[field] === true ? " checked" : ""}${shared.userSettings.state === "ok" ? "" : " disabled"}></label>`;

export async function saveAlert(box) {
    const uid = account.user?.uid;
    if (!uid) return;
    shared.actionError = "";
    try {
        await saveSettings(uid, { [box.dataset.alert]: box.checked });
    } catch (err) {
        if (account.user?.uid !== uid) return;
        shared.actionError = explainError(err);
    }
    render();
}

export async function ntfyAction(action) {
    const uid = account.user?.uid;
    if (!uid) return;
    const attempt = shared.ntfyTest;
    const box = document.getElementById("ntfy-topic");
    if (action === "ntfy-save") {
        const topic = (shared.ntfyDraft ?? box?.value ?? "").trim().replace(/^https?:\/\/ntfy\.sh\//, "");
        if (topic && !TOPIC_PATTERN.test(topic)) {
            Object.assign(attempt, { state: "error", message: "Solo lettere, cifre, - e _ (massimo 64)." });
            render();
            return;
        }
        try {
            await tellIfSlow(saveSettings(uid, { ntfy: topic }), () => {
                Object.assign(attempt, { state: "waiting", message: "" });
                render();
            });
            if (attempt !== shared.ntfyTest) return;
            shared.ntfyDraft = null;
            Object.assign(attempt, { state: "ok", message: topic ? "Salvato ✓" : "Argomento tolto: le uscite nuove resteranno solo in Novità." });
        } catch (err) {
            Object.assign(attempt, { state: "error", message: explainError(err) });
        }
        box?.blur();
        render();
        return;
    }
    // "Manda una prova": straight from the phone to ntfy, as GitHub will do
    Object.assign(attempt, { state: "sending", message: "" });
    render();
    try {
        const resp = await fetch("https://ntfy.sh/", {
            method: "POST",
            body: JSON.stringify({
                topic: shared.userSettings.data.ntfy, title: "CNS", tags: ["headphones"],
                message: "Le notifiche funzionano: ti scrivo quando un artista di Controllare pubblica qualcosa.",
            }),
        });
        if (!resp.ok) throw new Error(`ntfy ha risposto ${resp.status}`);
        Object.assign(attempt, { state: "ok", message: "Prova inviata: controlla il telefono ✓" });
    } catch (err) {
        Object.assign(attempt, { state: "error", message: `Prova non inviata: ${err.message}` });
    }
    render();
}

function backupCard() {
    const status = backupStatus.message
        ? `<p class="${backupStatus.ok ? "notice" : "error"}" role="status">${esc(backupStatus.message)}</p>` : "";
    return `<div class="card"><p>Un file con liste, note, segnalibri, canzoni spuntate e avvisi. Vale anche per l’app Android.</p>
        <div class="pair"><button class="btn small primary" data-action="backup-download"${shared.artists.state === "ok" ? "" : " disabled"}>Scarica la copia</button>
            <button class="btn small" data-action="backup-choose">Ripristina</button></div>
        <input type="file" id="backup-file" accept="application/json,.json" aria-label="File della copia" hidden>${status}</div>`;
}

export function downloadBackup() {
    const backup = buildBackup({
        artists: shared.artists.list, settings: shared.userSettings.data, novita: shared.novita.list, anteprime: shared.anteprime.list,
        email: account.user?.email || "",
    });
    const url = URL.createObjectURL(new Blob([JSON.stringify(backup, null, 1)], { type: "application/json" }));
    const link = Object.assign(document.createElement("a"), { href: url, download: backupFileName() });
    document.body.appendChild(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
    Object.assign(backupStatus, { ok: true, message: `Copia salvata: ${plural(shared.artists.list.length, "artista", "artisti")}` });
    render();
}

export async function restoreBackup(input) {
    const uid = account.user?.uid;
    const file = input.files?.[0];
    input.value = ""; // the same file can be chosen again
    if (!uid || !file) return;
    try {
        const backup = parseBackup(await file.text());
        const skipped = backup.skipped ? ` ${plural(backup.skipped, "non è valido e lo salto", "non sono validi e li salto")}.` : "";
        const day = dayOf(backup.saved);
        if (!(await ask({ title: "Ripristinare la copia?", confirm: "Ripristina",
            text: `Ripristino ${plural(backup.artists.length, "artista", "artisti")} dalla copia${day ? ` ${day}` : ""}.${skipped} Quelli con lo stesso codice vengono sostituiti, gli altri restano.` }))) return;
        if (account.user?.uid !== uid) return;
        const saving = [restoreArtists(uid, backup.artists)];
        if (backup.ntfy) saving.push(saveSettings(uid, { ntfy: backup.ntfy }));
        await tellIfSlow(Promise.all(saving), () => {
            if (account.user?.uid !== uid) return;
            Object.assign(backupStatus, { ok: true, message: WAITING });
            render();
        });
        if (account.user?.uid !== uid) return; // the message would be about the other account
        Object.assign(backupStatus, { ok: true, message: `Copia ripristinata: ${plural(backup.artists.length, "artista", "artisti")}` });
    } catch (err) {
        Object.assign(backupStatus, { ok: false, message: `Copia non ripristinata: ${err.code ? explainError(err) : err.message}.` });
    }
    render();
}

export function pageImpostazioni() {
    const section = (title, body) => `<section class="section"><h2 class="eyebrow">${title}</h2>${body}</section>`;
    const install = shared.installPrompt
        ? `<p class="muted">Aggiungila alla schermata Home per aprirla come un’app.</p>
            <button class="btn small" data-action="install">${icon("add")}Aggiungi alla schermata Home</button>` : "";
    const app = `<div class="card"><div class="between"><b>CNS sul web</b><a class="link" href="privacy.html">Privacy</a></div>${install}
        <p class="faint">${esc(buildLabel())}. Uscite, copertine e foto da Deezer; uscite annunciate da iTunes.</p></div>`;
    // On the PC two columns: the account and the app on the left, notifications and backup on the right
    return header("Impostazioni", "Account, notifiche e copia di sicurezza.") + notices()
        + `<div class="settings main"><div class="stack">${section("Account", accountCard())}${section("App", app)}</div>
        <div class="stack">${section("Notifiche", ntfyCard())}${notAllowed() ? "" : section("Copia di sicurezza", backupCard())}</div></div>`;
}
