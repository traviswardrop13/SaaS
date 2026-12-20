// Test the editable library on its own. The hub route tests check who may read it.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import ts from "typescript";

const source = readFileSync(new URL("../lib/creatorContent.ts", import.meta.url), "utf8");
const { outputText } = ts.transpileModule(source, { compilerOptions: {
  module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022,
} });
const out = {};
new Function("exports", outputText)(out);
const { hooks, prompts } = out.creatorContent;
assert.equal(hooks.length, 100);
assert.equal(new Set(hooks.map(h => h.text.trim().toLowerCase())).size, 100);
assert.deepEqual(new Set(hooks.map(h => h.type)), new Set([
  "Parent tips", "Is this normal?", "Speech myths", "A day as an SLP", "Show the app", "Funny and relatable",
]));
for (const { text } of hooks) {
  assert.ok(text.length > 0 && text.trim() === text);
  assert.doesNotMatch(text, /[\r\n<>@]|https?:|\b(diagnos\w*|guarantee\w*|cures?|fixes|replaces? therapy|in \d+ days|certified|CCC)\b/i);
}
assert.equal(prompts.length, 5);
assert.equal(new Set(prompts).size, 5);
for (const prompt of prompts) {
  assert.match(prompt, /parent|speech|education/i);
  assert.doesNotMatch(prompt, /[<>@]|https?:/i);
}
console.log("PASS Creator library • 100 unique openers in six filters and five prompts");
