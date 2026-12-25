import assert from "node:assert/strict";
import { test } from "node:test";
globalThis.location ??= { hash: "", hostname: "localhost", search: "" };
globalThis.localStorage ??= { getItem: () => null, setItem() {}, removeItem() {} };
const { calendarOf, calendarUrl } = await import("../calendario.js");

const item = (titolo, data) => ({ titolo, data, artista: "Ava & Max", tipo: "album" });

test("Aggiungi al calendario: giorno intero, anche a fine anno, e niente con una data rovinata", () => {
    const url = new URL(calendarUrl(item("Uno #1", "2026-12-31")));
    assert.equal(url.host, "calendar.google.com");
    assert.equal(url.searchParams.get("dates"), "20261231/20270101");
    assert.equal(url.searchParams.get("text"), "Esce Uno #1 (Ava & Max)");
    for (const day of ["", "2026-02-30", "boh", undefined]) assert.equal(calendarUrl(item("X", day)), "");
});

test("calendario: in arrivo dal primo mese, già uscite dall'ultimo", () => {
    const { coming, out } = calendarOf([item("C", "2027-01-08"), item("B", "2026-12-25"), item("Passata", "2026-12-20"), item("?", "")],
        [item("D", "2026-11-02"), item("E", "2026-12-24"), item("F", "2026-11-20")], "2026-12-25");
    const names = (months) => months.map(([month, list]) => [month, list.map((n) => n.titolo)]);
    assert.deepEqual(names(coming), [["dicembre 2026", ["B"]], ["gennaio 2027", ["C"]]]);
    assert.deepEqual(names(out), [["dicembre 2026", ["E"]], ["novembre 2026", ["F", "D"]]]);
});
