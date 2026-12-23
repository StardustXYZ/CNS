// The state shared by the pages: what Firebase and Deezer last said, and what is being done now.
// What gets replaced as a whole is in ``shared``, because a module cannot reassign another one's variables.

export const LISTS = {
    controllare: { label: "Controllare", path: "/" },
    recuperando: { label: "Recuperando", path: "/recuperando" },
    archivio: { label: "Archivio", path: "/" },
};

// Sign-in: state "loading" | "ready" | "unavailable" (Firebase did not load, e.g. offline the first time)
export const account = { state: "loading", user: null, error: "", busy: false };

export const backupStatus = { ok: true, message: "" }; // result of the last download or restore
export const TOPIC_PATTERN = /^[A-Za-z0-9_-]{1,64}$/;

// Search on Deezer: state "idle" | "loading" | "ok" | "error"
export const search = { query: "", state: "idle", results: [], error: "", timer: null, seq: 0 };

// Discographies from Deezer: artist id -> { state: "loading" | "ok" | "error", releases, savedAt, error }
export const discographies = new Map();

// What the artist page shows: kind filter ("" = all) and order, per artist (default: oldest
// first in Recuperando, newest first elsewhere)
export const discographyView = new Map();

export const shared = {
    swipeDirection: "", // "next" | "prev": slide-in of the page drawn after a swipe
    installPrompt: null, // Chrome's "add to home screen", when it offers it
    // What GitHub last wrote (stato/github): state "idle" | "loading" | "ok" | "error"
    github: { state: "idle", data: null, error: "" },
    // The account's artists: state "idle" | "loading" | "ok" | "error"
    artists: { state: "idle", list: [], error: "" },
    // The account's settings (utenti/{uid}: the ntfy topic) and its Novità (written by GitHub)
    userSettings: { state: "idle", data: {}, error: "" },
    novita: { state: "idle", list: [], error: "" },
    anteprime: { state: "idle", list: [], error: "" }, // announced releases ("In arrivo"), written by GitHub
    ntfyTest: { state: "", message: "" }, // "Manda una prova": "" | "sending" | "ok" | "error"
    ntfyDraft: null, // what is being typed in the topic box (kept when the page is redrawn)
    stopWatching: [],
    copied: false, // "Copia codice" was just pressed
    actionError: "", // a failed add/move/remove, shown on the page
    infoMessage: "", // something done for the user (e.g. moved to Controllare at the end of a discography)
    build: "", // the version, set by app.js
};
