import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import vm from "node:vm";

test("l’attivazione cancella soltanto le vecchie cache di CNS", async () => {
    const removed = [];
    const handlers = {};
    const caches = {
        keys: async () => ["cns-__BUILD__", "cns-covers", "cns-libs", "cns-2025", "cns-old-libs", "cnv-1", "other-cns-1"],
        delete: async (name) => removed.push(name),
    };
    const self = { addEventListener: (name, handler) => { handlers[name] = handler; }, clients: { claim() {} } };
    vm.runInNewContext(readFileSync(new URL("../sw.js", import.meta.url), "utf8"), { self, caches });
    let activation;
    handlers.activate({ waitUntil(promise) { activation = promise; } });
    await activation;
    assert.deepEqual(removed, ["cns-2025", "cns-old-libs"]);
});
