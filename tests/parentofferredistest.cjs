// Standalone integration check: put redis-server and redis-cli (7+) on PATH,
// then run node tests/parentofferredistest.cjs. A private, disposable Unix
// socket runs the project's actual Lua; email and Stripe are local fixtures.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const vm = require('node:vm');
const { once } = require('node:events');
const { spawn, execFile, execFileSync } = require('node:child_process');
const { promisify } = require('node:util');
const { setTimeout: delay } = require('node:timers/promises');
const ts = require('typescript');

function load(file, overrides = {}) {
  const name = path.join(__dirname, '..', 'lib', file);
  const compiled = ts.transpileModule(fs.readFileSync(name, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true }
  }).outputText;
  const mod = { exports: {} };
  vm.runInThisContext('(function(require,module,exports){' + compiled + '\n})', { filename: name })(
    id => Object.hasOwn(overrides, id) ? overrides[id] : require(id), mod, mod.exports);
  return mod.exports;
}

async function until(check, description) {
  for (let n = 0; n < 400; n++) {
    if (await check()) return;
    await delay(15);
  }
  throw Error('Timed out waiting for ' + description);
}

async function exercise(redis) {
  const now = Date.now();
  const address = 'parent@example.test';
  const namespace = 'sona:parent:premium:v1:test:';
  Object.assign(process.env, {
    PARENT_PREMIUM_APP_ORIGIN: 'https://parent.example.test', PARENT_PREMIUM_AUTH_SECRET: 'a'.repeat(32),
    PARENT_PREMIUM_STRIPE_MODE: 'test', PARENT_PREMIUM_STRIPE_KEY: 'sk_test_fixture',
    PARENT_PREMIUM_STRIPE_PRICE_ID: 'price_fixture', PARENT_PREMIUM_STRIPE_WEBHOOK_SECRET: 'whsec_fixture',
    PARENT_PREMIUM_TEST_MAILBOX: address, PARENT_PREMIUM_SELL: 'on',
    PARENT_PREMIUM_SALE_END_ISO: new Date(now + 5 * 3600000).toISOString()
  });
  const sent = [], sessions = new Map(), byKey = new Map();
  let beforeResponse = async () => {};
  const stripe = {
    prices: { retrieve: async id => ({ id, active: true, type: 'one_time', unit_amount: 2700, currency: 'usd' }) },
    checkout: { sessions: {
      create: async (body, { idempotencyKey }) => {
        if (!byKey.has(idempotencyKey)) {
          const id = 'cs_test_fixture' + (sessions.size + 1);
          byKey.set(idempotencyKey, { id, body });
          sessions.set(id, { id, status: 'open', url: 'https://checkout.example.test/' + id });
        }
        const prior = byKey.get(idempotencyKey);
        assert.deepEqual(body, prior.body, 'one Stripe key always carries exactly the same request');
        await beforeResponse(prior.id);
        return sessions.get(prior.id);
      },
      retrieve: async id => sessions.get(id)
    } }
  };
  const deliver = async msg => { sent.push(msg); return { ok: true }; };
  const api = load('parentOffer.ts', {
    stripe: function Stripe() { return stripe; },
    '@/lib/slpAuth': { kvCmd: args => redis(...args), kvConfigured: () => true },
    '@/lib/parentOfferChecks': load('parentOfferChecks.ts'), '@/lib/pricing': { FREE_MODE: false },
    '@/lib/parentAccessMail': { accessMailConfig: () => ({}) },
    '@/lib/mail': { mailConfigured: () => true, sendMail: deliver, sendParentAccountMail: deliver },
    '@/lib/rateLimit': { clientIp: () => '127.0.0.1', ipBucket: ip => ip }
  });
  const request = new Request('https://parent.example.test/');
  async function issue() {
    const { challenge } = await api.issueParentChallenge(request, address);
    assert.ok(challenge);
    const [code] = sent.at(-1).text.match(/\b\d{8}\b/);
    return { challenge, code, use: pin => api.useParentChallenge(request, address, challenge, pin) };
  }
  const otp = await issue();
  const simultaneous = await Promise.all(Array.from({ length: 16 }, () => otp.use(otp.code)));
  const valid = simultaneous.filter(Boolean);
  assert.equal(valid.length, 1, 'one attempt wins when sixteen requests submit one code');
  const parent = await api.parentAccount(valid[0]);
  assert.equal(parent.address, address);
  assert.equal(await redis('EXISTS', namespace + 'challenge:' + otp.challenge), 0);
  const sessionKeys = await redis('KEYS', namespace + 'session:*');
  assert.equal(sessionKeys.length, 1);
  assert.ok((await redis('TTL', sessionKeys[0])) > 2591900);
  const locked = await issue();
  const wrong = locked.code === '00000000' ? '00000001' : '00000000';
  for (let n = 0; n < 5; n++) assert.equal(await locked.use(wrong), null);
  assert.equal(await locked.use(locked.code), null, 'a locked challenge cannot mint a session');
  const expiring = await issue();
  const challengeKey = namespace + 'challenge:' + expiring.challenge;
  assert.equal(await redis('PEXPIRE', challengeKey, 1), 1);
  await until(async () => !(await redis('EXISTS', challengeKey)), 'server-side challenge expiration');
  assert.equal(await expiring.use(expiring.code), null);
  assert.deepEqual(await api.issueParentChallenge(request, address), { throttled: true });
  console.log('Passed: one-use code concurrency, session lifetime, lockout, expiry and real rate limits.');

  const checkout = (owner = parent, when = now) => api.createParentCheckout(owner, when);
  const pending = namespace + 'pending:' + parent.account;
  const binding = id => namespace + 'checkout:' + id;
  const race = await Promise.all(Array.from({ length: 16 }, () => checkout()));
  const urls = [...new Set(race.map(result => result.url).filter(Boolean))];
  assert.equal(urls.length, 1);
  assert.equal(sessions.size, 1);
  const first = await redis('GET', pending);
  assert.equal(await redis('GET', binding(first)), parent.account);
  assert.ok(race.every(result => result.url === urls[0] || result.processing));
  assert.deepEqual(await checkout(), { url: urls[0] });
  sessions.get(first).status = 'complete';
  assert.deepEqual(await checkout(), { processing: true });
  sessions.get(first).status = 'expired';
  const replacement = await checkout();
  assert.ok(replacement.url && replacement.url !== urls[0]);
  assert.equal(sessions.size, 2);
  assert.equal(await redis('GET', binding(first)), parent.account, 'old webhook binding stays usable');
  console.log('Passed: concurrent reservations, idempotent lookup, completed checkout and expired checkout replacement.');

  const repeatOwner = { ...parent, account: 'd'.repeat(64) };
  const repeatHold = namespace + 'pending:' + repeatOwner.account;
  let waiting = 0, releaseRetries;
  const retries = new Promise(resolve => { releaseRetries = resolve; });
  beforeResponse = async () => { waiting++; await retries; };
  const firstRequest = checkout(repeatOwner);
  let secondRequest;
  try {
    await until(() => waiting === 1, 'reserved checkout awaiting Stripe');
    secondRequest = checkout(repeatOwner);
    await until(() => waiting === 2, 'overlapping retry awaiting the same checkout');
  } finally {
    releaseRetries();
    await Promise.all([firstRequest, secondRequest]);
    beforeResponse = async () => {};
  }
  assert.deepEqual(await firstRequest, await secondRequest);
  const repeatWinner = await redis('GET', repeatHold);
  assert.equal((await firstRequest).url, sessions.get(repeatWinner).url);
  assert.equal(await redis('GET', binding(repeatWinner)), repeatOwner.account);
  assert.equal(sessions.size, 3, 'two in-flight provider retries publish exactly one checkout');
  console.log('Passed: overlapping provider replies can both publish the same session idempotently.');

  // Delay the first provider reply long enough for a second call to replace
  // its unpublished reservation. A late reply must never take the slot back.
  for (const expiry of ['reservation window', 'Redis key']) {
    const owner = { ...parent, account: (expiry === 'Redis key' ? 'b' : 'c').repeat(64) };
    const hold = namespace + 'pending:' + owner.account;
    let release, delayedId;
    const gate = new Promise(resolve => { release = resolve; });
    beforeResponse = async id => { delayedId = id; await gate; };
    const old = checkout(owner);
    let fresh;
    try {
      await until(() => !!delayedId, 'first provider response');
      beforeResponse = async () => {};
      if (expiry === 'Redis key') {
        assert.equal(await redis('PEXPIRE', hold, 1), 1);
        await until(async () => !(await redis('EXISTS', hold)), 'server-side reservation expiration');
      }
      fresh = await checkout(owner, now + 32 * 60000);
    } finally {
      release();
      await old;
    }
    assert.ok(fresh.url, expiry + ' recovers before the old reply');
    assert.deepEqual(await old, { processing: true });
    const winner = await redis('GET', hold);
    assert.equal(fresh.url, sessions.get(winner).url);
    assert.equal(await redis('GET', binding(winner)), owner.account);
    assert.equal(await redis('GET', binding(delayedId)), null, 'an obsolete checkout is never published');
  }
  console.log('Passed: stale deadline and real TTL recovery with a late competing provider response.');
}

async function main() {
  const version = execFileSync('redis-server', ['--version'], { encoding: 'utf8' }).trim();
  execFileSync('redis-cli', ['--version']);
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 's27-'));
  const socket = path.join(dir, 'redis.sock');
  const server = spawn('redis-server', ['--port', '0', '--unixsocket', socket, '--unixsocketperm', '700',
    '--dir', dir, '--save', '', '--appendonly', 'no'], { stdio: 'ignore' });
  const stopped = once(server, 'exit');
  const redis = async (...args) => {
    const { stdout } = await promisify(execFile)('redis-cli', ['-s', socket, '--json', ...args.map(String)]);
    return JSON.parse(stdout);
  };
  try {
    await until(() => {
      if (server.exitCode !== null) throw Error('Redis could not open its private test socket');
      return fs.existsSync(socket);
    }, 'private Redis');
    assert.equal(await redis('PING'), 'PONG');
    console.log(version);
    await exercise(redis);
  } finally {
    server.kill();
    await stopped;
    fs.rmSync(dir, { recursive: true, force: true });
  }
}
main().catch(error => { console.error(error); process.exitCode = 1; });
