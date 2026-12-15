// Exercise actual Studio authorization and parent route. Apple, Stripe, KV and
// generation are local fakes. A second check uses Apple's real signature verifier.
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import { rootCertificates } from "node:tls";
import { X509Certificate, generateKeyPairSync } from "node:crypto";

const require = createRequire(import.meta.url);
const ts = require("typescript");
const apple = require("@apple/app-store-server-library");
const { NextRequest } = require("next/server");
globalThis.fetch = () => { throw Error("Unexpected network call"); };
for (const key of Object.keys(process.env)) {
  if (/^(SONA_STUDIO_|STRIPE_|VERCEL_ENV)/.test(key)) delete process.env[key];
}

function load(file, mocks) {
  const source = readFileSync(new URL("../" + file, import.meta.url), "utf8");
  const js = ts.transpileModule(source, {compilerOptions: {
    target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS, esModuleInterop: true
  }}).outputText;
  const out = {};
  Function("exports", "require", js)(out, key => {
    if (key in mocks) return mocks[key];
    if (key === "next/server" || key === "node:crypto") return require(key);
    throw Error("Unexpected module " + key);
  });
  return out;
}
const env = process.env;
const bundle = "com.speaksona.app";
const product = bundle + ".annual";
const now = Date.now();
const claim = { transactionId: "22222", originalTransactionId: "11111", productId: product,
  type: apple.Type.AUTO_RENEWABLE_SUBSCRIPTION, subscriptionGroupIdentifier: "22245134",
  environment: "Production", bundleId: bundle, purchaseDate: now-1000, expiresDate: now+86400000 };
const info = { originalTransactionId: "11111", signedTransactionInfo: "current", status: 1 };
const status = { bundleId: bundle, appAppleId: 6785755867, environment: "Production",
  data: [{ subscriptionGroupIdentifier: "22245134", lastTransactions: [info] }] };
const lifetime = { ...claim, productId: bundle + ".lifetime", type: apple.Type.NON_CONSUMABLE,
  expiresDate: undefined, subscriptionGroupIdentifier: undefined };
let lifetimeResult = { signedTransactionInfo:"current" }, lifetimeLookups = 0;
let expectedEnvironment = "Production";
let offered = claim, current = claim, result = status, lookups = 0;
const device = "eyJhbGciOiJFUzI1NiJ9.e30." + "A".repeat(86);
class Verifier {
  constructor(roots, online, environment, app, appId) {
    assert.equal(roots.length, 1); assert.equal(online, true);
    assert.equal(environment, expectedEnvironment); assert.equal(app, bundle); assert.equal(appId, status.appAppleId);
  }
  async verifyAndDecodeTransaction(input) {
    if (input === device) return offered;
    if (input === "current") return current;
    throw new apple.VerificationException(apple.VerificationStatus.VERIFICATION_FAILURE);
  }
}
class AppleAPI {
  async getTransactionInfo(id) {
    assert.equal(id, lifetime.transactionId);
    lifetimeLookups++;
    if (!lifetimeResult) throw Error("private Apple error");
    return lifetimeResult;
  }
  async getAllSubscriptionStatuses(id, filters) {
    assert.deepEqual(filters,[apple.Status.ACTIVE]);
    assert.equal(id, claim.originalTransactionId);
    lookups++;
    if (!result) throw Error("private Apple error");
    return result;
  }
}
const account = "valid@example.com";
const item = { price: { id: "price_StudioOnly", recurring: { interval:"month", interval_count:1 } },
  current_period_end: Math.floor(now / 1000) + 3600, quantity:1 };
const live = { id:"sub_abc", status:"active", metadata:{ plan:"slp-pro", slp: account }, items: { data: [item] } };
let subscription = live;
class Stripe {
  subscriptions = { retrieve: async id => { assert.equal(id, "sub_abc"); return subscription; } };
}
let freeMode = false, hasKV = true;
const deps = {
  "@/lib/pricing": {get FREE_MODE(){return freeMode;}},
  "@/lib/slpAuth": {kvConfigured:()=>hasKV},
  stripe: Stripe,
  "@/lib/caseload": {
    readPlan: async (email, _kv, kind) => {
      assert.equal(email, account); assert.equal(kind, "pro"); return { sub:"sub_abc" };
    },
    isPlanFor: (s, email, kind) => s.metadata.plan === "slp-" + kind && s.metadata.slp === email,
  },
  "@apple/app-store-server-library": { ...apple, AppStoreServerAPIClient:AppleAPI, SignedDataVerifier:Verifier }
};
const access = load("lib/studioAccess.ts", deps);
let calls = [], originalCalls = [], limited = false, authorReady = false;
const brief = { kind:"book", sound:"R", interests:["space"], tone:"silly", length:4, play:"find", revision:0 };
const route = load("app/api/studio/route.ts", {
  ...deps,
  "@/lib/studioAccess":access,
  "@/lib/studioJobsReadiness": { jobsAvailableForCreation: async () => true },
  "@/lib/origin":load("lib/origin.ts", {}),
  "@/lib/rateLimit": { rateLimit:async () => limited ? new Response(null, {status:429}) : null },
  "@/lib/studio": {
    originals: () => ({
      originalsReady: () => authorReady, originalsAvailableForSales: async () => authorReady,
      generateOriginal: async (input, actor) => {
        originalCalls.push([input,actor]);
        return {ok:true,source:"ai",activity:{kind:input.kind}};
      },
    }),
    readBrief: v => JSON.stringify(v) === JSON.stringify(brief) ? brief : null,
    generateStudio: async (b, actor) => { calls.push([b,actor]); return { activity:{kind:b.kind}, source:"ai" }; },
  },
});
function post(payload = { transaction:device, brief }, headers = {}) {
  return route.POST(new NextRequest("https://app.speaksona.com/api/studio", { method:"POST",
    body:JSON.stringify(payload), headers:{ "Content-Type":"application/json", ...headers } }));
}
env.SONA_STUDIO_CLINICIANS = account;
assert.equal(await access.clinicianStudioAccess(account), false);
assert.equal((await post()).status, 404);
assert.equal((await route.GET()).status,404);
env.SONA_STUDIO_ENABLED = "1";
assert.equal(await access.clinicianStudioAccess(" VALID@EXAMPLE.com "), true);
assert.equal(await access.clinicianStudioAccess("invalid@example.com"), false);
assert.equal(await access.clinicianStudioAccess(""), false);
delete env.SONA_STUDIO_CLINICIANS;
assert.equal(await access.clinicianStudioAccess(account), false);
env.STRIPE_SECRET_KEY = "sk_test_local_only";
env.STRIPE_PRICE_ID_SLP_STUDIO = item.price.id;
assert.equal(await access.clinicianStudioAccess(account), true);
for (const change of [
  {metadata:{plan:"slp-pro", slp:"other@example.com"}}, {metadata:{plan:"other", slp:account}}, {status:"canceled"},
  {items:{data:[{...item, price:{...item.price,id:"price_ordinary"}}]}},
  {items:{data:[{...item, current_period_end:1}]}},
]) {
  subscription = {...live,...change};
  assert.equal(await access.clinicianStudioAccess(account), false);
}
assert.equal((await post()).status, 503); // missing Apple credentials
assert.equal((await route.GET()).status,503);
Object.assign(env, {
  SONA_STUDIO_APPLE_ROOTS:new X509Certificate(rootCertificates[0]).raw.toString("base64"),
  SONA_STUDIO_APPLE_PRIVATE_KEY:"no-live-key", SONA_STUDIO_APPLE_KEY_ID:"test",
  SONA_STUDIO_APPLE_ISSUER_ID:"test"
});
// Preflight describes the Premium entitlement, never a separate purchasable product.
// Local ephemeral key material is used only for the readiness check.
env.SLP_AUTH_SECRET = "studio-test-fixture-for-readiness";
env.SONA_STUDIO_PARENT_SALES = "1";
assert.equal((await route.GET()).status,503);
env.SONA_STUDIO_APPLE_PRIVATE_KEY = generateKeyPairSync("ec", { namedCurve:"prime256v1" }).privateKey.export({type:"pkcs8",format:"pem"});
for (const key of ["SONA_STUDIO_HOURLY","SONA_STUDIO_DAILY"]) {
  for (const invalid of ["0","-1","1.5","not-a-number",""]) {
    env[key]=invalid;
    assert.equal((await route.GET()).status,503);
  }
  delete env[key];
}
assert.equal((await route.GET()).status,503); // no writer configured
authorReady = true;
for (const value of [undefined,"true","0","1"]) {
  if (value === undefined) delete env.SONA_STUDIO_PARENT_SALES;
  else env.SONA_STUDIO_PARENT_SALES=value;
  const ready = await route.GET();
  assert.deepEqual(await ready.json(), {ok:true,entitlement:"full"});
  assert.match(ready.headers.get("cache-control"),/no-store/);
}
limited = true; assert.equal((await route.GET()).status,503); limited = false;
for (const key of ["SONA_STUDIO_APPLE_ROOTS","SONA_STUDIO_APPLE_KEY_ID","SONA_STUDIO_APPLE_ISSUER_ID",
    "SONA_STUDIO_APPLE_PRIVATE_KEY","SLP_AUTH_SECRET"]) {
  const previous = env[key];
  delete env[key];
  assert.equal((await route.GET()).status,503);
  env[key] = previous;
}
hasKV = false; assert.equal((await route.GET()).status,503); hasKV = true;
freeMode = true; assert.equal((await route.GET()).status,503); freeMode = false;
env.VERCEL_ENV = "production"; env.SONA_STUDIO_APPLE_SANDBOX = "1";
assert.equal((await route.GET()).status,503);
assert.equal((await post()).status,503);
delete env.SONA_STUDIO_APPLE_SANDBOX;
assert.equal((await post(undefined, { Origin:"https://other.invalid" })).status,403);
assert.equal((await post({ transaction:device, brief, prompt:"private" })).status,400);
assert.equal((await post({ transaction:device, brief:{name:"private"} })).status,400);
assert.equal((await post({ transaction:"a".repeat(32768), brief })).status,413);
assert.equal((await post({ transaction:"bad", brief })).status,401);
assert.equal((await post({ brief })).status,401);
limited = true; assert.equal((await post()).status,429); limited = false;
const revoked = [{revocationDate:now-1},{revocationType:"REFUND_FULL"},{revocationReason:0},{revocationPercentage:100000}];
const invalid = [{expiresDate:now-1},{expiresDate:undefined},{expiresDate:Infinity},{purchaseDate:NaN},...revoked,{isUpgraded:true},
  {productId:bundle+".studio.monthly"},{productId:bundle+".lifetime"},{productId:bundle+".unknown"},
  {type:apple.Type.NON_CONSUMABLE},{transactionId:"unknown"},
  {type:"Consumable"},{environment:"Sandbox"},{bundleId:"other.app"},{originalTransactionId:""},
  {subscriptionGroupIdentifier:"123"},{purchaseDate:now+60000}];
for (const change of invalid) {
  offered = {...claim,...change}; assert.equal((await post()).status,401);
}
offered = claim;
assert.equal(lookups,0);
for (const change of [...invalid, {productId:bundle+".weekly"},{transactionId:"3333"},{originalTransactionId:"4444"}]) {
  current = {...claim,...change}; assert.equal((await post()).status,401);
}
current = claim;
for (const change of [{appAppleId:42},{environment:"Sandbox"},{bundleId:"other.app"},{data:[]},
  {data:[{...status.data[0],subscriptionGroupIdentifier:"123"}]}]) {
  result = {...status,...change}; assert.equal((await post()).status,401);
}
for (const change of [{status:2},{status:5},{originalTransactionId:"3333"},{signedTransactionInfo:"forged"}]) {
  result = {...status,data:[{ ...status.data[0],lastTransactions:[{...info,...change}] }]};
  assert.equal((await post()).status,401);
}
result = null;
const unavailable = await post();
assert.equal(unavailable.status,503);
assert.doesNotMatch(await unavailable.text(),/private Apple error/);
result = status;
assert.deepEqual(calls,[]);
const original = { kind:"game", sound:"R", length:4, idea:"Help a rocket reach the moon." };
assert.equal((await post({original})).status,401);
assert.equal((await post({original,transaction:device,entitlement:"full"})).status,400);
offered = current = {...claim,productId:bundle+".studio.monthly"};
assert.equal((await post({original,transaction:device})).status,401);
offered = claim;
current = {...claim,revocationDate:now-1};
assert.equal((await post({original,transaction:device})).status,401);
assert.deepEqual(originalCalls,[]);
current = claim;
assert.equal((await post({original,transaction:device})).status,200);
assert.deepEqual(originalCalls,[[original,"11111"]]);
delete env.SONA_STUDIO_PARENT_SALES;
const success = await post();
assert.equal(success.status,200);
assert.match(success.headers.get("cache-control"),/no-store/);
assert.deepEqual(await success.json(),{ok:true,activity:{kind:"book"},source:"ai"});
assert.deepEqual(calls,[[brief,"11111"]]);
for (const suffix of [".weekly",".monthly"]) {
  offered = current = {...claim, productId:bundle+suffix};
  assert.equal((await post()).status,200);
}
assert.equal(calls.length,3);
const subscriptionLookups = lookups;
const invalidLifetime = [...revoked,{environment:"Sandbox"},{bundleId:"other.app"},
  {subscriptionGroupIdentifier:"22245134"},{expiresDate:now+60000},
  {type:apple.Type.AUTO_RENEWABLE_SUBSCRIPTION},{productId:product}];
for (const change of invalidLifetime) {
  offered = {...lifetime,...change}; assert.equal((await post()).status,401);
}
assert.equal(lifetimeLookups,0);
offered = current = lifetime;
assert.equal((await post()).status,200);
assert.equal(lifetimeLookups,1);
for (const change of [...invalidLifetime,{transactionId:"3333"},{originalTransactionId:"4444"}]) {
  current = {...lifetime,...change}; assert.equal((await post()).status,401);
}
current=lifetime;
lifetimeResult={}; assert.equal((await post()).status,401);
lifetimeResult={signedTransactionInfo:"forged"}; assert.equal((await post()).status,401);
lifetimeResult=null; assert.equal((await post()).status,503);
assert.equal(lookups,subscriptionLookups);
assert.equal(calls.length,4);
env.VERCEL_ENV="preview"; env.SONA_STUDIO_APPLE_SANDBOX="1";
expectedEnvironment="Sandbox";
offered=current={...claim,environment:"Sandbox"};
assert.equal((await post()).status,401); // Apple status environment must match, too.
result={...status,environment:"Sandbox",appAppleId:undefined};
assert.equal((await post()).status,200);
offered=current={...offered,subscriptionGroupIdentifier:"11111111"};
assert.equal((await post()).status,401);
assert.equal(calls.length,5);
delete env.SONA_STUDIO_APPLE_SANDBOX;
env.VERCEL_ENV="production"; expectedEnvironment="Production";
// No Apple credential or service is used. A plausible payload missing the
// signing chain must fail inside Apple's real verifier, before the API call.
const real = load("lib/studioAccess.ts", { ...deps, "@apple/app-store-server-library":{...apple,AppStoreServerAPIClient:AppleAPI} });
const raw = device.replace(".e30.", "."+Buffer.from(JSON.stringify(claim)).toString("base64url")+".");
const count = lookups+lifetimeLookups;
assert.equal(await real.parentStudioActor(raw),null);
assert.equal(lookups+lifetimeLookups,count);
console.log("PASS Studio Premium subscriptions and lifetime, sandbox isolation, signed receipt validation, clinician add-on, disabled routes and generation boundary");
