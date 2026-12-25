// The bookmark of Recuperando: which releases of an artist were listened to or skipped.
// It is saved in the artist's document as ``fatte``: { <release key>: { s: "a" | "s" | "n", t: time } }
// ("a" = ascoltato, "s" = saltato, "n" = non è suo). The key is the one of the merged release in
// discografia.js (kind + title without version marks), so a new remix of a release already
// listened to does not come back in the queue. Pure functions, no network.
import { normalize } from "./deezer.js";
import { arrange } from "./discografia.js";

export const LISTENED = "a";
export const SKIPPED = "s";
export const NOT_MINE = "n"; // the release of an artist with the same name: hidden everywhere
// What a discography to catch up holds by default: compilations are left out
export const DEFAULT_KINDS = ["album", "ep", "single", "featuring"];

// Old web keys may contain e.g. "straße" where Android saved "strasse".
// Keep the original paths for deletion. Leave arbitrary backup keys untouched.
function bookmarkKey(key) {
    if (!/[^\x00-\x7F]/.test(key)) return key;
    return key.replace(/^([a-z]+\|)([\p{L}\p{N} ]+)$/u, (_, family, title) => family + normalize(title));
}

export function marksByKey(raw = {}) {
    const marks = {};
    for (const [key, mark] of Object.entries(raw)) {
        const k = bookmarkKey(key);
        if (!Object.hasOwn(marks, k) || mark?.t >= marks[k]?.t) marks[k] = mark;
    }
    return marks;
}

/** The releases that are really of this artist, and the ones hidden with "Non è suo". */
export function visibleGroups(groups, fatte = {}) {
    const marks = marksByKey(fatte || {});
    return groups.filter((g) => marks[g.key]?.s !== NOT_MINE);
}
export function hiddenGroups(groups, fatte = {}) {
    const marks = marksByKey(fatte || {});
    return groups.filter((g) => marks[g.key]?.s === NOT_MINE);
}

/** The queue of an artist: the releases of the chosen kinds, oldest first, split in done and to do. */
export function queueOf(groups, fatte = {}, kinds = DEFAULT_KINDS) {
    fatte = marksByKey(fatte);
    const all = arrange(visibleGroups(groups, fatte).filter((g) => kinds.includes(g.kind)), "", true);
    const pending = all.filter((g) => !fatte[g.key]);
    const listened = all.filter((g) => fatte[g.key]?.s === LISTENED).length;
    const skipped = all.filter((g) => fatte[g.key]?.s === SKIPPED).length;
    return { all, pending, next: pending[0] || null, listened, skipped, total: all.length, finished: all.length > 0 && !pending.length };
}

/** A copy of ``fatte`` with one release marked as listened (or skipped). */
export function mark(fatte, key, state = LISTENED, now = Date.now()) {
    return { ...fatte, [key]: { s: state, t: now } };
}

/** "Arrivato qui": every release of the queue up to this one (included) counts as listened;
 * the ones already marked keep their state. */
export function markUpTo(queueAll, key, fatte, now = Date.now()) {
    const index = queueAll.findIndex((g) => g.key === key);
    if (index === -1) return fatte;
    const result = { ...fatte };
    queueAll.slice(0, index + 1).forEach((g, i) => {
        if (!result[g.key]) result[g.key] = { s: LISTENED, t: now + i }; // in order, so "undo" goes back one at a time
    });
    return result;
}

/** A copy of ``fatte`` without the most recent mark (and that mark's key, or null). */
export function undoLast(fatte) {
    let lastKey = null;
    for (const [key, value] of Object.entries(fatte || {})) {
        if (value?.s === NOT_MINE) continue; // a hidden release comes back only with "Rimetti"
        if (!lastKey || (value?.t || 0) >= (fatte[lastKey]?.t || 0)) lastKey = key;
    }
    if (!lastKey) return { fatte: fatte || {}, key: null };
    const { [lastKey]: _removed, ...rest } = fatte;
    return { fatte: rest, key: lastKey };
}

/** Undo the mark of one release ("non l'ho ancora ascoltato"). */
export function unmark(fatte, key) {
    const { [key]: _removed, ...rest } = fatte || {};
    return rest;
}

/** "12 di 51" with the percentage for the progress bar. */
export function progress(queue) {
    const done = queue.listened + queue.skipped;
    return { done, total: queue.total, percent: queue.total ? Math.round((done / queue.total) * 100) : 0 };
}

// Keep concurrent edits to other releases and songs, including keys containing dots.
export function artistChanges({ FieldPath, deleteField }, fields, before) {
    const args = [];
    const sameMark = (a, b) => a === b || (a && b && a.s === b.s && a.t === b.t);
    function diff(path, old, next) {
        for (const key of new Set([...Object.keys(old), ...Object.keys(next)])) {
            const value = next[key];
            if (path[0] === "canzoni" && path.length === 1) {
                diff([...path, key], old[key] || {}, value || {});
            } else if (old[key] !== value) {
                if (path[0] !== "canzoni" && sameMark(old[key], value)) continue;
                args.push(new FieldPath(...path, key), Object.hasOwn(next, key) ? value : deleteField());
            }
        }
    }
    for (const [name, value] of Object.entries(fields)) {
        if (name === "fatte") {
            const raw = before.fatte || {};
            const old = marksByKey(raw);
            const next = marksByKey(value);
            for (const key of Object.keys(raw)) {
                const k = bookmarkKey(key);
                if (k !== key && !sameMark(old[k], next[k])) args.push(new FieldPath(name, key), deleteField());
            }
            for (const k of Object.keys(old)) {
                if (!Object.hasOwn(raw, k) && !Object.hasOwn(next, k)) delete old[k];
            }
            diff([name], old, next);
        } else if (name === "canzoni" || name === "compare") diff([name], before[name] || {}, value);
        else if (name === "ascoltare" || name === "voti") { // an entry is saved whole
            const old = before[name] || {};
            for (const key of new Set([...Object.keys(old), ...Object.keys(value)])) {
                if (JSON.stringify(old[key]) !== JSON.stringify(value[key])) args.push(new FieldPath(name, key), Object.hasOwn(value, key) ? value[key] : deleteField());
            }
        }
        else args.push(new FieldPath(name), value);
    }
    return args;
}
