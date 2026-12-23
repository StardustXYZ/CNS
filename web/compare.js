// "Compare in": the songs of an artist on other people's records. GitHub finds them at night
// (compare/{Deezer id}, the same for everybody); what a person decides about a song is in
// their own artist, "compare": {song key: {s, t}}. The Android app has the same rules
// (mobile/lib/data/compare_in.dart). Pure functions (tested in web/test/compare.test.mjs).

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

/** A copy of the choices with the same one for all these songs. */
export const choose = (choices, keys, state, now) => ({ ...choices, ...Object.fromEntries(keys.map((key) => [key, { s: state, t: now }])) });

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
