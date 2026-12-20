// Bookmark of Recuperando: queue, listened/skipped, "arrivato qui", undo, end of the discography.
import assert from "node:assert/strict";
import { test } from "node:test";
import { groupReleases, releaseFromApi } from "../discografia.js";
import { LISTENED, NOT_MINE, SKIPPED, hiddenGroups, mark, markUpTo, progress, queueOf, undoLast, unmark, visibleGroups } from "../segnalibro.js";

let next = 1;
const rel = (title, date, type = "single") => releaseFromApi({ id: next++, title, release_date: date, record_type: type });

// League of Legends, a few real titles (Deezer, November 2026)
const groups = groupReleases([
    rel("Warriors", "2014-09-19"),
    rel("Legends Never Die", "2017-09-21"),
    rel("Legends Never Die (Remix)", "2018-01-10"),
    rel("RISE", "2018-09-24"),
    rel("Take Over", "2020-09-23"),
    rel("Arcane League of Legends (Soundtrack from the Animated Series)", "2021-11-20", "album"),
    rel("Worlds Collection", "2022-01-01", "compile"),
    rel("GODS", "2023-10-03"),
], "League of Legends");
const keyOf = (title) => groups.find((g) => g.main.title === title).key;

test("la coda va dalla più vecchia e lascia fuori le raccolte", () => {
    const q = queueOf(groups);
    assert.deepEqual(q.all.map((g) => g.main.title), ["Warriors", "Legends Never Die", "RISE", "Take Over", "Arcane League of Legends (Soundtrack from the Animated Series)", "GODS"]);
    assert.equal(q.next.main.title, "Warriors");
    assert.equal(q.total, 6); // the remix is a version of Legends Never Die
    assert.equal(q.finished, false);
});

test("Ascoltato e Salta fanno avanzare il segnalibro", () => {
    let fatte = mark({}, keyOf("Warriors"), LISTENED, 1);
    fatte = mark(fatte, keyOf("Legends Never Die"), SKIPPED, 2);
    const q = queueOf(groups, fatte);
    assert.equal(q.next.main.title, "RISE");
    assert.equal(q.listened, 1);
    assert.equal(q.skipped, 1);
    assert.deepEqual(progress(q), { done: 2, total: 6, percent: 33 });
});

test("«Arrivato qui» segna tutto fino a quella uscita, senza cambiare le saltate", () => {
    const start = mark({}, keyOf("Legends Never Die"), SKIPPED, 1);
    const fatte = markUpTo(queueOf(groups).all, keyOf("Take Over"), start, 100);
    const q = queueOf(groups, fatte);
    assert.equal(q.next.main.title, "Arcane League of Legends (Soundtrack from the Animated Series)");
    assert.equal(fatte[keyOf("Legends Never Die")].s, SKIPPED);
    assert.equal(fatte[keyOf("Take Over")].s, LISTENED);
    assert.equal(q.listened, 3);
});

test("«Annulla» toglie l'ultimo segno, uno alla volta", () => {
    let fatte = markUpTo(queueOf(groups).all, keyOf("RISE"), {}, 100); // Warriors, Legends, RISE
    let undone = undoLast(fatte);
    assert.equal(undone.key, keyOf("RISE"));
    undone = undoLast(undone.fatte);
    assert.equal(undone.key, keyOf("Legends Never Die"));
    assert.equal(queueOf(groups, undone.fatte).next.main.title, "Legends Never Die");
    assert.deepEqual(undoLast({}), { fatte: {}, key: null });
    fatte = unmark(fatte, keyOf("Warriors"));
    assert.equal(queueOf(groups, fatte).next.main.title, "Warriors");
});

test("fine della discografia e uscite nuove in fondo alla coda", () => {
    const fatte = markUpTo(queueOf(groups).all, keyOf("GODS"), {}, 1);
    assert.equal(queueOf(groups, fatte).finished, true);
    // A new release comes out: the queue is open again, with only that one
    const withNew = [...groups, ...groupReleases([rel("Ignite (2026)", "2026-11-13")], "League of Legends")];
    const q = queueOf(withNew, fatte);
    assert.equal(q.finished, false);
    assert.equal(q.next.main.title, "Ignite (2026)");
    assert.equal(q.pending.length, 1);
});

test("i tipi scelti decidono cosa entra nella coda", () => {
    const q = queueOf(groups, {}, ["album"]);
    assert.deepEqual(q.all.map((g) => g.main.title), ["Arcane League of Legends (Soundtrack from the Animated Series)"]);
    assert.equal(queueOf([], {}).finished, false); // nothing to catch up is not "finished"
});

test("scrive solo le differenze, anche per Annulla e titoli con punti", async () => {
    const { artistChanges } = await import("../segnalibro.js");
    const sdk = { FieldPath: class { constructor(...keys) { return keys; } }, deleteField: () => null };
    const key = "album|a.b/[c]";
    const fatte = mark({}, "old", LISTENED, 1);
    const next = mark(fatte, key, SKIPPED, 2);
    assert.deepEqual(artistChanges(sdk, { fatte: structuredClone(fatte) }, { fatte }), []);
    assert.deepEqual(artistChanges(sdk, { fatte: next }, { fatte }), [["fatte", key], next[key]]);
    assert.deepEqual(artistChanges(sdk, { fatte: undoLast(next).fatte }, { fatte: next }), [["fatte", key], null]);
    const before = { canzoni: { [key]: { x: 1, "b.c": 2 } } };
    assert.deepEqual(artistChanges(sdk, { canzoni: { [key]: { x: 1 } } }, before), [["canzoni", key, "b.c"], null]);
});

test("segnalibro precedente del web e di Android, compreso Annulla", async () => {
    const { artistChanges, marksByKey } = await import("../segnalibro.js");
    const groups = groupReleases([rel("Straße", "2020-01-01")], "Delta");
    const fatte = mark({}, "single|straße", LISTENED, 1);
    assert.equal(queueOf(groups, fatte).listened, 1);
    assert.equal(queueOf(groups, mark({}, "single|strasse")).listened, 1);
    const sdk = { FieldPath: class { constructor(...keys) { return keys; } }, deleteField: () => null };
    assert.deepEqual(artistChanges(sdk, { fatte: structuredClone(marksByKey(fatte)) }, { fatte }), []);
    const next = undoLast(marksByKey(fatte)).fatte;
    assert.deepEqual(artistChanges(sdk, { fatte: next }, { fatte }), [["fatte", "single|straße"], null]);
});

test("«Non è suo» toglie l'uscita da discografia, coda e conteggi, e si può rimettere", () => {
    const key = keyOf("RISE");
    const before = queueOf(groups);
    const fatte = mark({ [keyOf("Warriors")]: { s: LISTENED, t: 1 } }, key, NOT_MINE, 5);
    const q = queueOf(groups, fatte);
    assert.equal(q.total, before.total - 1);
    assert.equal(q.listened, 1);
    assert.ok(!q.all.some((g) => g.key === key));
    assert.ok(!visibleGroups(groups, fatte).some((g) => g.key === key));
    assert.deepEqual(hiddenGroups(groups, fatte).map((g) => g.key), [key]);
    const back = unmark(fatte, key);
    assert.equal(queueOf(groups, back).total, before.total);
    assert.equal(hiddenGroups(groups, back).length, 0);
});

test("«Annulla l'ultimo» non tocca le uscite nascoste", () => {
    const hidden = { [keyOf("RISE")]: { s: NOT_MINE, t: 9 } };
    assert.equal(undoLast({ ...hidden, [keyOf("Warriors")]: { s: LISTENED, t: 1 } }).key, keyOf("Warriors"));
    assert.deepEqual(undoLast(hidden), { fatte: hidden, key: null });
});

test("«Arrivato qui» non segna come ascoltata un'uscita nascosta", () => {
    const hidden = { [keyOf("RISE")]: { s: NOT_MINE, t: 9 } };
    const after = markUpTo(queueOf(groups, hidden).all, keyOf("Take Over"), hidden, 20);
    assert.equal(after[keyOf("RISE")].s, NOT_MINE);
});
