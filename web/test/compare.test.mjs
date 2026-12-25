// "Compare in": what is shown, what is to confirm, the choices and how they can be taken back.
import assert from "node:assert/strict";
import { test } from "node:test";
import { linkSite, writtenSong, addedSong, choose, forget, HEARD, MINE, NOT_MINE, songsOf, splitSongs, toggleHeard, withAdded } from "../compare.js";
import { trackIdFromLink } from "../deezer.js";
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

const TRACK = { id: 77, title: "Halo (Live)", link: "https://www.deezer.com/track/77", release_date: "2015-03-02",
    artist: { id: 5, name: "Altro" }, contributors: [{ id: 5, name: "Altro" }, { id: 80, name: "Lei" }],
    album: { id: 9, title: "Concerto", cover_big: "https://cdn.example/c.jpg", release_date: "2015-03-01" } };

test("una canzone aggiunta a mano resta quando si ascolta, e si può togliere", () => {
    const { key, canzone } = addedSong(TRACK);
    assert.equal(key, "halo");
    let choices = { [key]: { s: MINE, t: 1, canzone } };
    const view = () => splitSongs(withAdded(songs, choices), choices);
    let song = view().shown.find((s) => s.key === key);
    assert.deepEqual([song.title, song.artists, song.record, song.date, song.added], ["Halo (Live)", ["Altro", "Lei"], "Concerto", "2015-03-02", true]);
    choices = toggleHeard(choices, song, 2);
    assert.equal(view().heard, 1);
    choices = toggleHeard(choices, song, 3);
    assert.deepEqual(choices[key], { s: MINE, t: 3, canzone });
    choices = forget(choices, key);
    assert.equal(view().shown.length, 2);
});

test("se poi la trova anche GitHub, la canzone aggiunta non è doppia", () => {
    const { key, canzone } = addedSong(TRACK);
    const choices = { [key]: { s: MINE, t: 1, canzone } };
    const found = songsOf({ canzoni: [doc("halo", "confermare", "9", "2015-03-02")] });
    assert.deepEqual(withAdded(found, choices), found);
    assert.equal(splitSongs(found, choices).shown.length, 1);
    const otherKey = songsOf({ canzoni: [doc("halo dal vivo", "certa", "9", "2015-03-02", { link: TRACK.link })] });
    assert.equal(withAdded(otherKey, choices).length, 1);
});

test("una canzone scritta a mano: artisti, chiave e sito del link", () => {
    const song = (fields) => writtenSong({ title: "Medicine", artist: "Harry Styles", ...fields });
    assert.deepEqual([song().key, song().canzone.artisti], ["medicine", ["Harry Styles"]]);
    assert.deepEqual(song({ by: "harry styles" }).canzone.artisti, ["Harry Styles"]);
    assert.deepEqual(song({ by: "Tyler, The Creator" }).canzone.artisti, ["Tyler, The Creator", "Harry Styles"]);
    assert.equal(song({ title: "?!" }).key, "a mano 63-33");
    assert.equal(song({ title: "唱" }).key, "唱");
    const choices = { medicine: { s: MINE, t: 1, canzone: song().canzone } };
    assert.equal(splitSongs(withAdded(songs, choices), choices).shown.find((s) => s.key === "medicine").added, true);
    for (const [link, site] of [["https://www.deezer.com/track/1", "deezer"], ["https://open.spotify.com/track/a", "spotify"], ["https://spotify.link/a", "spotify"],
        ["https://youtu.be/a", "altro"], ["https://finto-spotify.com/a", "altro"], ["javascript:alert(1)", ""], ["", ""]]) assert.equal(linkSite(link), site, link);
});

test("dati aggiunti rovinati non rompono la pagina", () => {
    for (const canzone of [null, 3, "x", {}, { titolo: 4 }]) assert.deepEqual(withAdded([], { a: { s: MINE, t: 1, canzone } }), []);
    assert.deepEqual(withAdded([], { a: null }), []);
});

test("il codice della canzone si legge dal link", () => {
    assert.equal(trackIdFromLink("https://www.deezer.com/it/track/3135556?utm=x"), "3135556");
    assert.equal(trackIdFromLink("deezer.com/track/12"), "12");
    for (const no of ["https://www.deezer.com/it/album/12", "https://example.com/track/12", "Halo", "", null]) assert.equal(trackIdFromLink(no), null);
});
