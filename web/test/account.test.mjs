import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import vm from "node:vm";

test("il cambio account azzera bozza e prove ntfy, anche con una risposta in ritardo", async () => {
    // The three modules as one script, with the calls to Firebase replaced
    const source = ["stato.js", "account.js", "impostazioni.js"].map((name) =>
        readFileSync(new URL(`../${name}`, import.meta.url), "utf8")
            .replace(/^import [^;]+;/gm, "").replace(/^export /gm, "")).join("\n");
    const box = { value: "prima", blur() { this.blurred = true; } };
    let finish;
    const saved = new Promise((resolve) => { finish = resolve; });
    const watch = () => () => {};
    const context = vm.createContext({
        document: { getElementById: () => box },
        watchDocument: watch, watchArtists: watch, watchAnteprime: watch, watchNovita: watch,
        saveSettings: () => saved, tellIfSlow: (saving) => saving,
    });
    const run = (code) => vm.runInContext(code, context);
    run(source);
    run('function render() {} account.user = { uid: "a" }; followAccount(); shared.ntfyDraft = "prima"');
    const pending = run('ntfyAction("ntfy-save")');
    run('shared.ntfyTest.state = "sending"; account.user = { uid: "b" }; followAccount()');
    assert.equal(run("shared.ntfyDraft"), null);
    assert.equal(run("shared.ntfyTest.state"), "");
    assert.equal(box.value, "");
    assert.ok(box.blurred);
    run('shared.ntfyDraft = "seconda"');
    finish();
    await pending;
    assert.equal(run("shared.ntfyDraft"), "seconda");
    assert.equal(run("shared.ntfyTest.message"), "");
});
