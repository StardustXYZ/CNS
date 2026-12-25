// "Compare in": the songs of an artist on other people's records. GitHub finds them at night
// (compare/{Deezer id}, the same for everybody); what a person decides about a song is in
// their own artist, "compare": {song key: {s, t}}. The Android app has the same rules
// (mobile/lib/data/compare_in.dart). A song added by hand is kept whole in its own choice
// ("canzone", with the names of GitHub's document), so nothing else has to know about it. Pure functions (tested in web/test/compare.test.mjs).

import { baseTitle } from "./discografia.js";
import { normalize, safeUrl, trackIdFromLink } from "./deezer.js";

export const MINE = "c";     // "È suo": a song to confirm that was accepted
export const NOT_MINE = "n"; // "Non è suo": hidden
export const HEARD = "a";    // listened to (and so accepted)
const STATES = [MINE, NOT_MINE, HEARD];

const text = (value) => (typeof value === "string" ? value : "");

/** The songs of GitHub's document, without the ones that cannot be used. */
export function songsOf(document) {
    const list = Array.isArray(document?.canzoni) ? document.canzoni : [];
    return list.filter((s) => s && text(s.chiave) && text(s.titolo)).map((s) => ({
        key: s.chiave,
        sure: s.stato === "certa",
        title: s.titolo,
        artists: (Array.isArray(s.artisti) ? s.artisti : []).filter((name) => text(name)),
        record: text(s.disco),
        recordId: text(s.disco_id),
        date: text(s.data),
        cover: text(s.copertina),
        link: text(s.link),
    }));
}

/** What is saved for a song of Deezer added by hand: its key and its data. */
export function addedSong(track) {
    const album = track.album || {};
    const names = [track.artist, ...(track.contributors || [])].map((a) => text(a?.name)).filter(Boolean);
    return {
        key: normalize(baseTitle(track.title)) || `deezer ${track.id}`,
        canzone: {
            titolo: text(track.title), artisti: [...new Set(names)], disco: text(album.title), disco_id: album.id ? String(album.id) : "",
            data: text(track.release_date) || text(album.release_date), copertina: text(album.cover_big) || text(album.cover),
            link: text(track.link) || `https://www.deezer.com/track/${track.id}`,
        },
    };
}

/** What is saved for a song Deezer does not have, written by hand. ``by`` is who made the record: without it the song is only of ``artist``. */
export function writtenSong({ title, artist, by = "", link = "" }) {
    const name = title.trim(), other = by.trim();
    return {
        key: normalize(baseTitle(name)) || `a mano ${[...name].map((c) => c.codePointAt(0)).join("-")}`, // a title made only of symbols
        canzone: { titolo: name, artisti: [...(other && normalize(other) !== normalize(artist) ? [other] : []), artist],
            disco: "", disco_id: "", data: "", copertina: "", link: link.trim() },
    };
}

/** The site a song's link belongs to: "deezer", "spotify", "altro", or "" when it is not a web address. */
export function linkSite(link) {
    if (!safeUrl(link)) return "";
    const host = new URL(link.trim()).hostname.toLowerCase();
    const on = (site) => host === site || host.endsWith(`.${site}`);
    if (on("deezer.com") || on("deezer.page.link")) return "deezer";
    return on("spotify.com") || on("spotify.link") ? "spotify" : "altro";
}

/** GitHub's songs and the ones added by hand, except those GitHub has found too. */
export function withAdded(songs, choices = {}) {
    const keys = new Set(songs.map((s) => s.key));
    const tracks = new Set(songs.map((s) => trackIdFromLink(s.link)).filter(Boolean));
    const added = Object.entries(choices).filter(([, c]) => c?.canzone && typeof c.canzone === "object")
        .flatMap(([key, c]) => songsOf({ canzoni: [{ ...c.canzone, chiave: key }] }));
    return [...songs, ...added.filter((s) => !keys.has(s.key) && !tracks.has(trackIdFromLink(s.link))).map((s) => ({ ...s, added: true }))];
}

const choiceOf = (choices, key) => {
    const s = Object.hasOwn(choices || {}, key) ? choices[key]?.s : "";
    return STATES.includes(s) ? s : "";
};
const newestFirst = (a, b) => b.date.localeCompare(a.date) || a.title.localeCompare(b.title);

/** What the page shows: the artist's songs, the records to confirm and the songs hidden. */
export function splitSongs(songs, choices = {}) {
    const shown = [], hidden = [], records = new Map();
    for (const song of [...songs].sort(newestFirst)) {
        const s = choiceOf(choices, song.key);
        if (s === NOT_MINE) hidden.push(song);
        else if (s || song.sure) shown.push({ ...song, heard: s === HEARD });
        else {
            const id = song.recordId || `${song.record}|${song.artists[0] || ""}`;
            if (!records.has(id)) records.set(id, { id, title: song.record || song.title, artists: song.artists, date: song.date, cover: song.cover, songs: [] });
            records.get(id).songs.push(song);
        }
    }
    return { shown, hidden, toConfirm: [...records.values()], heard: shown.filter((s) => s.heard).length };
}

/** A copy of the choices with the same one for all these songs (what was added by hand stays). */
export const choose = (choices, keys, state, now) => ({ ...choices, ...Object.fromEntries(keys.map((key) => {
    const canzone = Object.hasOwn(choices, key) ? choices[key]?.canzone : null;
    return [key, { s: state, t: now, ...(canzone ? { canzone } : {}) }];
})) });

/** A copy without the choice of one song: it goes back to what GitHub says of it. */
export function forget(choices, key) {
    const next = { ...choices };
    delete next[key];
    return next;
}

/** Tick or untick "Ascoltata". A song that had been confirmed stays confirmed. */
export function toggleHeard(choices, song, now) {
    if (choiceOf(choices, song.key) !== HEARD) return choose(choices, [song.key], HEARD, now);
    return song.sure ? forget(choices, song.key) : choose(choices, [song.key], MINE, now);
}
