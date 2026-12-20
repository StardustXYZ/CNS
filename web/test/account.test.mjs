import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import vm from "node:vm";

test("il cambio account azzera bozza e prove ntfy, anche con una risposta in ritardo", async () => {
    const source = readFileSync(new URL("../app.js", import.meta.url), "utf8");
    const box = { value: "prima", blur() { this.blurred = true; } };
    let finish;
    const saved = new Promise((resolve) => { finish = resolve; });
    const watch = () => () => {};
    const context = vm.createContext({
        document: { getElementById: () => box },
        watchDocument: watch, watchArtists: watch, watchAnteprime: watch, watchNovita: watch,
        saveSettings: () => saved,
    });
    const run = (code) => vm.runInContext(code, context);
    run(source.slice(source.indexOf("const BUILD"), source.indexOf("function render()")));
    run('function render() {} account.user = { uid: "a" }; followAccount(); ntfyDraft = "prima"');
    const pending = run('ntfyAction("ntfy-save")');
    run('ntfyTest.state = "sending"; account.user = { uid: "b" }; followAccount()');
    assert.equal(run("ntfyDraft"), null);
    assert.equal(run("ntfyTest.state"), "");
    assert.equal(box.value, "");
    assert.ok(box.blurred);
    run('ntfyDraft = "seconda"');
    finish();
    await pending;
    assert.equal(run("ntfyDraft"), "seconda");
    assert.equal(run("ntfyTest.message"), "");
});
