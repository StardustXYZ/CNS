// "Compare in": what is shown, what is to confirm, the choices and how they can be taken back.
import assert from "node:assert/strict";
import { test } from "node:test";
import { choose, forget, HEARD, MINE, NOT_MINE, songsOf, splitSongs, toggleHeard } from "../compare.js";
import { artistChanges } from "../segnalibro.js";

const doc = (chiave, stato, disco_id, data, more = {}) =>
    ({ chiave, stato, titolo: chiave.toUpperCase(), artisti: ["Altro"], disco: `Disco ${disco_id}`, disco_id, data, copertina: "", link: "", ...more });
const songs = songsOf({ canzoni: [
    doc("vecchia", "certa", "1", "2001-01-01"), doc("nuova", "certa", "2", "2020-01-01"),
    doc("forse", "confermare", "9", "2010-01-01"), doc("chissa", "confermare", "9", "2010-01-01"), doc("boh", "confermare", "8", "2015-01-01"),
] });
const keys = (list) => list.map((s) => s.key);

test("le certe si vedono, le altre si confermano disco per disco", () => {
    const { shown, toConfirm, hidden, heard } = splitSongs(songs);
    assert.deepEqual(keys(shown), ["nuova", "vecchia"]);
    assert.deepEqual(toConfirm.map((r) => [r.id, keys(r.songs)]), [["8", ["boh"]], ["9", ["chissa", "forse"]]]);
    assert.deepEqual([hidden.length, heard], [0, 0]);
});

test("è suo, non è suo e il ritorno indietro", () => {
    let choices = choose({}, ["forse", "chissa"], MINE, 1);
    assert.deepEqual(keys(splitSongs(songs, choices).shown), ["nuova", "chissa", "forse", "vecchia"]);
    choices = choose(choices, ["forse", "nuova"], NOT_MINE, 2);
    assert.deepEqual(keys(splitSongs(songs, choices).hidden), ["nuova", "forse"]);
    choices = forget(forget(choices, "forse"), "nuova");
    const back = splitSongs(songs, choices);
    assert.deepEqual(keys(back.shown), ["nuova", "chissa", "vecchia"]);
    assert.deepEqual(keys(back.toConfirm.find((r) => r.id === "9").songs), ["forse"]);
});

test("ascoltata si toglie senza perdere la conferma", () => {
    const [sure, unsure] = [songs[0], songs[2]];
    const ticked = toggleHeard(toggleHeard({}, sure, 5), unsure, 5);
    assert.equal(splitSongs(songs, ticked).heard, 2);
    assert.equal(ticked.forse.s, HEARD);
    assert.deepEqual(toggleHeard(toggleHeard(ticked, sure, 6), unsure, 6), { forse: { s: MINE, t: 6 } });
});

test("un documento mancante o rovinato non rompe la pagina", () => {
    for (const bad of [null, {}, { canzoni: "x" }, { canzoni: [null, 3, { chiave: "a" }, { titolo: "b" }] }]) assert.deepEqual(songsOf(bad), []);
    const [song] = songsOf({ canzoni: [{ chiave: "constructor", titolo: "Constructor", artisti: 4 }] });
    assert.deepEqual([song.artists, song.date], [[], ""]);
    assert.equal(splitSongs([song], { altro: 3 }).toConfirm.length, 1); // not the object's own "constructor"
    assert.equal(splitSongs([song], { constructor: { s: "z" } }).toConfirm.length, 1);
});

test("si salva solo la canzone cambiata", () => {
    const sdk = { FieldPath: class { constructor(...path) { this.path = path; } }, deleteField: () => null };
    const plain = (args) => args.map((x) => (x instanceof sdk.FieldPath ? x.path : x));
    const before = { compare: { a: { s: "c", t: 1 }, "b.c": { s: "n", t: 1 } } };
    assert.deepEqual(plain(artistChanges(sdk, { compare: { a: { s: "c", t: 1 }, d: { s: "a", t: 2 } } }, before)),
        [["compare", "b.c"], null, ["compare", "d"], { s: "a", t: 2 }]);
    assert.deepEqual(plain(artistChanges(sdk, { compare: { d: { s: "a", t: 2 } } }, {})), [["compare", "d"], { s: "a", t: 2 }]);
});
