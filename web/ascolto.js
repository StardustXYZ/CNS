// What a person notes about single releases, in the artist's document (the same rules as mobile/lib/data/ascolto.dart):
// "ascoltare": {release key: {t, titolo, tipo, data, copertina, link}}, to listen to later;
// "voti": {release key: {v, nota, t}}, a vote from 1 to 5 and a note.
import { KINDS } from "./discografia.js";
import { LISTENED, marksByKey, NOT_MINE } from "./segnalibro.js";

export const MAX_VOTE = 5;
export const MAX_NOTE = 500;

const text = (v) => (typeof v === "string" ? v : "");
/** Release key -> what is saved about it, without what cannot be used. */
export const notesOf = (value) => (value && typeof value === "object" && !Array.isArray(value)
    ? Object.fromEntries(Object.entries(value).filter(([, d]) => d && typeof d === "object")) : {});

/** "Da ascoltare": the releases of all the artists, the last added first, without the ones listened to or of a namesake. */
export function laterOf(artists) {
    return artists.flatMap((a) => {
        const marks = marksByKey(a.fatte || {});
        return Object.entries(notesOf(a.ascoltare)).filter(([key, d]) => text(d.titolo) && ![LISTENED, NOT_MINE].includes(marks[key]?.s))
            .map(([key, d]) => ({ artist: a, key, title: d.titolo, kind: Object.hasOwn(KINDS, text(d.tipo)) ? d.tipo : "album", date: text(d.data),
                cover: text(d.copertina), link: text(d.link), time: Number(d.t) || 0 }));
    }).sort((x, y) => y.time - x.time || x.title.localeCompare(y.title));
}

export const laterNote = (release, kind, now) => ({
    t: now, titolo: release.title, tipo: kind, data: release.date || "", copertina: release.cover || "", link: release.link || "" });

/** The vote (0: none) and the note of a release. */
export function voteOf(a, key) {
    const d = notesOf(a?.voti)[key] || {};
    return { vote: Number.isInteger(d.v) && d.v >= 1 && d.v <= MAX_VOTE ? d.v : 0, note: text(d.nota) };
}

/** A copy with this vote and note; without either, the release is taken away. */
export function withVote(votes, key, vote, note, now) {
    const next = { ...votes };
    delete next[key];
    if (vote || note.trim()) next[key] = { v: vote, nota: note.trim(), t: now };
    return next;
}
