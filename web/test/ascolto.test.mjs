import assert from "node:assert/strict";
import { test } from "node:test";
import { laterOf, voteOf, withVote } from "../ascolto.js";
import { buildBackup, parseBackup } from "../copia.js";
import { artistChanges } from "../segnalibro.js";

test("Da ascoltare: le ultime prima, senza quelle ascoltate o non sue, dati rovinati ignorati", () => {
    const note = (titolo, t) => ({ titolo, t, tipo: "album" });
    const a = { id: "1", nome: "X", ascoltare: { "album|uno": note("Uno", 1), "album|due": note("Due", 3), "album|tre": note("Tre", 2), "album|quattro": note("Quattro", 4),
        "album|vuota": { titolo: 5 }, "album|rotta": "x" }, fatte: { "album|due": { s: "a", t: 1 }, "album|quattro": { s: "n", t: 1 } } };
    assert.deepEqual(laterOf([a, { id: "2" }, { id: "3", ascoltare: [] }]).map((r) => r.title), ["Tre", "Uno"]);
});

test("voto e nota: si salvano, si cambiano e si tolgono", () => {
    let voti = withVote({}, "k", 4, " bello ", 1);
    assert.deepEqual(voteOf({ voti }, "k"), { vote: 4, note: "bello" });
    voti = withVote(voti, "k", 0, "solo nota", 2);
    assert.deepEqual(voteOf({ voti }, "k"), { vote: 0, note: "solo nota" });
    assert.deepEqual(withVote(voti, "k", 0, "  ", 3), {});
    for (const v of [9, -1, "4", null]) assert.equal(voteOf({ voti: { k: { v } } }, "k").vote, 0);
});

test("si salva solo la voce cambiata, e la copia di sicurezza le tiene", () => {
    class FieldPath { constructor(...parts) { this.parts = parts; } }
    const old = { a: { v: 1, nota: "", t: 1 }, b: { v: 2, nota: "", t: 1 } };
    const args = artistChanges({ FieldPath, deleteField: () => null }, { voti: { a: { ...old.a } } }, { voti: old });
    assert.deepEqual(args.map((x) => x?.parts ?? x), [["voti", "b"], null]);
    const file = JSON.stringify(buildBackup({ artists: [{ id: "80", nome: "X", lista: "controllare", voti: old, ascoltare: { k: { titolo: "U" } } }] }));
    const [saved] = parseBackup(file).artists;
    assert.deepEqual([saved.voti, saved.ascoltare], [old, { k: { titolo: "U" } }]);
});
