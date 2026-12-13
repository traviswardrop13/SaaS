// A family can be linked before OR after seeing a public post. Both orders
// must disqualify the visit without adding a family identifier to checkout.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const { NextRequest } = require("next/server");
const ts = require("typescript");
function load(name) {
  if (!name.startsWith("@/")) return require(name);
  const file = new URL("../" + name.slice(2) + ".ts", import.meta.url);
  const js = ts.transpileModule(readFileSync(file, "utf8"), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true },
  }).outputText;
  const mod = {exports:{}};
  new Function("require","module","exports",js)(load, mod, mod.exports);
  return mod.exports;
}
const { middleware, config } = load("@/middleware");
const calls = [];
const url = "https://fake-kv.invalid";
process.env.KV_REST_API_URL = url;
process.env.KV_REST_API_TOKEN = "test";
process.env.SONA_PARTNERS = "1";
globalThis.fetch = async (target, opts) => {
  assert.equal(target,url);
  calls.push(JSON.parse(opts.body));
  return Response.json({result:"OK"});
};
const req = (path, cookie="") => new NextRequest("https://app.speaksona.com"+path,{headers:{cookie}});
const id = "a".repeat(32);
for (const path of ["/join.html?slp=private&inv=never-copy","/api/family/login","/api/slp/redeem","/api/pilot","/api/slp/covered"]) {
  if (path.startsWith("/api/")) assert.ok(config.matcher.includes(path));
  const first = await middleware(req(path));
  assert.match(first.headers.get("set-cookie") || "", /sona_care=1; .*HttpOnly/);
  const res = await middleware(req(path,"sona_public="+id));
  assert.ok(res.headers.get("x-middleware-next"));
  assert.deepEqual(calls.pop(),["SET","partner:care:"+id,"1"]);
}
assert.equal(calls.length,0);
assert.equal((await middleware(req("/today.html"))).headers.get("set-cookie"),null);
process.env.SONA_PARTNERS = "0";
assert.equal((await middleware(req("/join.html?slp=private"))).headers.get("set-cookie"),null);
globalThis.fetch = async () => { throw new Error("offline"); };
const offline = await middleware(req("/api/family/login","sona_public="+id));
assert.ok(offline.headers.get("x-middleware-next"));
assert.equal(offline.cookies.get("sona_care").value,"1");
console.log("PASS care traffic never enters attribution and invalidates pending visits without transmitting family data");
