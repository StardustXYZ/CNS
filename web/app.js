// CNS (Chi Ni Sindimu) – app for the phone (and the PC).
// Pages are chosen by the hash (#/, #/recuperando, …), as in CNV's phone version: the
// menu stays on one line and a sideways swipe moves to the next or previous page.
// Every Google account has its own lists in Firebase (utenti/{code}/artisti); artists are
// found on Deezer. (A module: strict mode is implied.)
// This file listens to the events and starts the app; every page has its own module.
import "./gesti.js";
import { startFirebase } from "./firebase.js";
import { account, search, shared } from "./stato.js";
import { openDetails } from "./comuni.js";
import { currentView, render, route } from "./naviga.js";
import { accountAction, followAccount } from "./account.js";
import { clearNovita } from "./novita.js";
import { resetSearch, scheduleSearch } from "./cerca.js";
import { alertAction, artistAction, saveNote } from "./artista.js";
import { discographyAction, releaseMenu } from "./uscite.js";
import { compareAction, typeSong } from "./apparizioni.js";
import { laterAction } from "./dopo.js";
import { bookmarkAction } from "./recupero.js";
import { downloadBackup, ntfyAction, restoreBackup, saveAlert } from "./impostazioni.js";

shared.build = "__BUILD__"; // replaced by app/build_site.py with the build time

// ------------------------------------------------------------------ events

window.addEventListener("hashchange", () => {
    shared.actionError = "";
    shared.infoMessage = "";
    const { path, params } = route();
    if (path === "/cerca" && params.get("q") === null && document.activeElement?.id !== "search") {
        resetSearch(); // a new search starts empty
    }
    render();
    window.scrollTo(0, 0);
    if (path === "/cerca") document.getElementById("search")?.focus();
});

document.addEventListener("click", (e) => {
    const button = e.target.closest("[data-action]");
    if (!button) return;
    const action = button.dataset.action;
    if (["sign-in", "sign-out", "copy-uid", "delete-account"].includes(action)) accountAction(action);
    if (["add", "move", "remove"].includes(action)) artistAction(button);
    if (["disco-kind", "disco-order", "disco-reload"].includes(action)) discographyAction(button);
    if (action.startsWith("bm-") && action !== "bm-auto") bookmarkAction(button);
    if (action.startsWith("compare-")) compareAction(button);
    if (action.startsWith("later-")) laterAction(button);
    if (action === "alert-kind") alertAction(button);
    if (action === "ntfy-save" || action === "ntfy-test") ntfyAction(action);
    if (action === "backup-download") downloadBackup();
    if (action === "backup-choose") document.getElementById("backup-file")?.click();
    if (action === "release-menu") releaseMenu(button);
    if (action === "reload") location.reload();
    if (action === "novita-clear") clearNovita();
    if (action === "install" && shared.installPrompt) {
        shared.installPrompt.prompt();
        shared.installPrompt.userChoice.finally(() => { shared.installPrompt = null; render(); });
    }
});

document.addEventListener("input", (e) => {
    if (e.target.id === "ntfy-topic") shared.ntfyDraft = e.target.value;
    if (e.target.dataset.song) typeSong(e.target.dataset.id, e.target.dataset.song, e.target.value);
    if (e.target.id !== "search") return;
    search.query = e.target.value;
    scheduleSearch();
});

document.addEventListener("change", (e) => {
    if ("nota" in e.target.dataset) saveNote(e.target);
    if (e.target.dataset.action === "bm-auto") bookmarkAction(e.target);
    if (e.target.dataset.alert) saveAlert(e.target);
    if (e.target.id === "backup-file") restoreBackup(e.target);
});

document.addEventListener("focusout", (e) => {
    // After leaving the note box, draw the page again with what was saved
    if ("nota" in e.target.dataset || "song" in e.target.dataset || e.target.id === "ntfy-topic") setTimeout(render, 0);
});

document.addEventListener("toggle", (e) => {
    const key = e.target.dataset?.fold;
    if (key) openDetails[e.target.open ? "add" : "delete"](key);
}, true);

window.addEventListener("beforeinstallprompt", (e) => {
    e.preventDefault(); // shown as a button in Impostazioni instead of Chrome's banner
    shared.installPrompt = e;
    if (currentView().key === "impostazioni") render();
});

// ------------------------------------------------------------------ start

render();

startFirebase((user) => {
    account.state = "ready";
    account.user = user;
    followAccount();
    render();
}).catch(() => {
    account.state = "unavailable";
    render();
});

if ("serviceWorker" in navigator) {
    navigator.serviceWorker.register("sw.js").catch(() => { /* works without, just not offline */ });
}
