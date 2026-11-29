const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const ts = require('typescript');
const path = require('node:path');
const {timingSafeEqual} = require('node:crypto');
const stripeDir = path.dirname(require.resolve('stripe'));
const {createWebhooks} = require(path.join(stripeDir,'Webhooks.js'));
const {NodeCryptoProvider} = require(path.join(stripeDir,'crypto/NodeCryptoProvider.js'));

const code = (name) => ts.transpileModule(fs.readFileSync(name, 'utf8'),
  {compilerOptions: {module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,esModuleInterop:true}}).outputText;
function load(name, custom = {}) {
  const module = {exports:{}};
  vm.runInThisContext('(function(require,module,exports){'+code(name)+'\n})',
    {filename:name})((x)=>x in custom?custom[x]:require(x),module,module.exports);
  return module.exports;
}

const C = load('lib/parentOfferChecks.ts');
const account = 'a'.repeat(64), id = 'price_example', cs = 'cs_test_abc', pi = 'pi_example';
const price = {id,type:'one_time',unit_amount:2700,currency:'usd',active:true};
const session = {
  id:cs,mode:'payment',status:'complete',payment_status:'paid',livemode:false,amount_total:2700,currency:'usd',
  metadata:{source:C.OFFER_SOURCE,parentAccount:account},client_reference_id:account,payment_intent:pi,
  line_items:{data:[{price,quantity:1}],has_more:false}
};
const charge = {paid:true,captured:true,refunded:false,disputed:false,amount_refunded:0,amount:2700,currency:'usd'};
const intent = {id:pi,livemode:false,status:'succeeded',amount_received:2700,currency:'usd',latest_charge:charge};
assert.equal(C.parentOfferPayment(session,account,id,false),pi);
for(const invalid of [
  {mode:'subscription'}, {payment_status:'unpaid'}, {status:'open'}, {amount_total:5999},
  {currency:'eur'}, {livemode:true}, {client_reference_id:'b'.repeat(64)}, {metadata:{source:'other'}},
  {line_items:{data:[],has_more:false}}, {line_items:{data:[{price,quantity:2}]}},
  {line_items:{data:[{price:{...price,id:'price_wrong'},quantity:1}]}},
  {line_items:{data:[{price,quantity:1}],has_more:true}}, {payment_intent:'cs_other'},
]) assert.equal(C.parentOfferPayment({...session,...invalid},account,id,false),null,JSON.stringify(invalid));
assert.equal(C.canSellPrice(price,id),true);
assert.equal(C.canSellPrice({...price,active:false},id),false);
assert.equal(C.parentOfferPayment({...session,line_items:{data:[{price:{...price,active:false},quantity:1}]}},account,id,false),pi);
assert.equal(C.canUnlockParentPremium(intent,pi,false),true);
for(const invalid of [{refunded:true},{disputed:true},{amount_refunded:1},{paid:false},{captured:false},{currency:'eur'}])
  assert.equal(C.canUnlockParentPremium({...intent,latest_charge:{...charge,...invalid}},pi,false),false);
assert.equal(C.canUnlockParentPremium({...intent,latest_charge:'ch_unexpanded'},pi,false),false);
assert.equal(C.mailbox('  CAREGIVER@example.test  '),'caregiver@example.test');
assert.equal(C.mailbox('No-email'),'');
assert.match(C.USE_PARENT_CHALLENGE_LUA,/issued\.ok ~= "OK"/);
assert.match(C.USE_PARENT_CHALLENGE_LUA,/if n > 5/);
assert.match(C.USE_PARENT_CHALLENGE_LUA,/redis\.call\("DEL", KEYS\[1\], KEYS\[2\]\)/);

const db = new Map();
const out = [], providerRequests = [], providerAccepted = new Map();
let unpaid = false, recipient = undefined, providerFail = false, mailWriteFail = false;
let refund = false, lastCreate = undefined, createCalls = 0, failKv = false;
let createCheckout = async () => ({id:cs,url:'https://checkout.stripe.com/c/pay/x'});
const checkoutStatus = new Map();
process.env.PARENT_PREMIUM_AUTH_SECRET = 'a'.repeat(32);
process.env.PARENT_PREMIUM_STRIPE_KEY = 'sk_test_mock';
process.env.PARENT_PREMIUM_STRIPE_WEBHOOK_SECRET = 'whsec_test_mock';
process.env.PARENT_PREMIUM_STRIPE_MODE = 'test';
process.env.PARENT_PREMIUM_STRIPE_PRICE_ID = id;
process.env.PARENT_PREMIUM_TEST_MAILBOX = 'parent@example.test';
process.env.PARENT_PREMIUM_APP_ORIGIN = 'https://sona-staging.example.test';
process.env.PARENT_PREMIUM_ACCESS_MAIL_KEY = 're_mock_key';
process.env.PARENT_PREMIUM_ACCESS_MAIL_FROM = 'Sona Test <qa@example.test>';
process.env.PARENT_PREMIUM_SALE_END_ISO = new Date(Date.now()+3600000).toISOString();
const real = {webhooks:createWebhooks({
  createDefaultCryptoProvider:()=>new NodeCryptoProvider(),
  secureCompare:(a,b)=>a.length===b.length && timingSafeEqual(Buffer.from(a),Buffer.from(b)),
})};
const stripe = {
  prices:{retrieve:async()=>price},
  checkout:{sessions:{
    create:async (p,o) => {createCalls++;lastCreate={p,o};return createCheckout(p,o);},
    retrieve:async (which,opts) => opts?.expand ? {...session,metadata:lastCreate.p.metadata,
      customer_email:recipient??lastCreate.p.customer_email, payment_status:unpaid?'unpaid':'paid',
      client_reference_id:lastCreate.p.client_reference_id} : {id:which,status:checkoutStatus.get(which) ?? 'open',url:'https://checkout.stripe.com/c/pay/x'},
  }},
  paymentIntents:{retrieve:async()=>({...intent,latest_charge:{...charge,refunded:refund}})},
  webhooks:real.webhooks,
};
const kvCmd = async ([op,k,...args]) => {
  if(failKv)return undefined;
  if(op==='SET'){if(mailWriteFail&&args[0]==='sent')return undefined;if(args.includes('NX')&&db.has(k))return null;db.set(k,args[0]);return 'OK';}
  if(op==='GET')return db.get(k)??null;
  if(op==='DEL')return db.delete(k)?1:0;
  if(op==='SMEMBERS')return Array.from(db.get(k)??[]);
  if(op==='SADD'){const members=db.get(k)??new Set();const prev=members.size;members.add(args[0]);db.set(k,members);return members.size-prev;}
  if(op==='EVAL'){
    if(k.startsWith('-- parent-checkout:reserve')){
      const [_,key,expected,attempt]=args;
      if ((db.get(key) ?? '')!==expected) return 0;
      db.set(key,attempt);
      return 1;
    }
    if(k.startsWith('-- parent-checkout:publish')){
      const [_,key,binding,attempt,sessionId,accountId]=args;
      const current=db.get(key);
      if(current!==attempt && current!==sessionId) return 0;
      db.set(binding,accountId);
      db.set(key,sessionId);
      return 1;
    }
    if(k===C.USE_PARENT_CHALLENGE_LUA){
      const [_,ck,ak,sk,expected,stored]=args;
      const got=db.get(ck); if(!got)return 0;
      const n=(db.get(ak)??0)+1;db.set(ak,n);
      if(n>5||got!==expected||db.has(sk))return 0;
      db.set(sk,stored); db.delete(ck); db.delete(ak);return 1;
    }
    const [_,id]=args;const n=(db.get(id)??0)+1;db.set(id,n);return n;
  }
  throw new Error('Unexpected command '+op);
};
const M = load('lib/mail.ts');
const A = load('lib/parentAccessMail.ts', {'@/lib/mail':M});
async function fakeFetch(url, init) {
  assert.equal(url, 'https://api.resend.com/emails');
  const key = init.headers['Idempotency-Key'];
  const body = JSON.parse(init.body);
  assert.equal(init.headers.Authorization, 'Bearer re_mock_key', 'parent credentials are separate from campaign mail');
  assert.equal(body.from, 'Sona Test <qa@example.test>');
  if (body.subject === 'Your Sona parent sign-in code') {
    if (providerFail) return Response.json({});
    out.push(body);
    return Response.json({id:'code-test-id'});
  }
  providerRequests.push({key,body});
  if (providerFail) return new Response('{}',{status:503});
  if (!providerAccepted.has(key)) providerAccepted.set(key, body);
  else assert.deepEqual(providerAccepted.get(key),body,'provider replay uses identical payload');
  return Response.json({id:'resend-test-id'});
}
const P = load('lib/parentOffer.ts',{
  stripe:function(){return stripe;},
  '@/lib/parentAccessMail':{...A,sendPaidParentAccess:(...args)=>A.sendPaidParentAccess(...args,fakeFetch)},
  '@/lib/pricing':{FREE_MODE:false},
  '@/lib/parentOfferChecks':C,'@/lib/slpAuth':{kvCmd,kvConfigured:()=>true},
  '@/lib/mail':{
    mailConfigured:()=>false,
    sendParentAccountMail:(msg,mailer)=>M.sendParentAccountMail(msg,mailer,fakeFetch),
  },
  '@/lib/rateLimit':{clientIp:()=> '127.0.0.1',ipBucket:x=>x}
});

const {approvedHtml}=load('app/parents/lifetime/approvedHtml.ts');
const landing=load('app/parents/lifetime/route.ts',
  {'./approvedHtml':{approvedHtml},'@/lib/parentOffer':P});
(async()=>{
 const req = new Request('https://app.speaksona.com/api/parent-offer');
 const email='parent@example.test';
 assert.deepEqual(await P.issueParentChallenge(req,'random@example.test'),{invalid:true});
 assert.equal(out.length,0,'staging code email restricted to dedicated test inbox');
 process.env.PARENT_PREMIUM_TEST_MAILBOX='missing-receipt@example.test';
 providerFail=true;
 await assert.rejects(P.issueParentChallenge(req,'missing-receipt@example.test'));
 assert.equal([...db.keys()].filter(k=>k.includes(':challenge:')).length,0,'undelivered code is removed');
 providerFail=false;
 process.env.PARENT_PREMIUM_TEST_MAILBOX=email;
 const started=await P.issueParentChallenge(req,email);
 const pin=out.at(-1).text.match(/\b\d{8}\b/)[0];
 assert.equal(await P.useParentChallenge(req,'other@example.test',started.challenge,pin),null,'wrong mailbox');
 assert.equal(await P.useParentChallenge(req,email,started.challenge,'x'),null,'invalid code format');
 const sessionToken=await P.useParentChallenge(req,email,started.challenge,pin);
 const owner=await P.parentAccount(sessionToken);
 assert.equal(owner.address,email);
 assert.equal(await P.useParentChallenge(req,email,started.challenge,pin),null,'consumed code replay');
 assert.equal(await P.parentAccount('b'.repeat(64)),null,'random session token');
 const locked=await P.issueParentChallenge(req,email);
 const lockedPin=out.at(-1).text.match(/\b\d{8}\b/)[0];
 const wrong=lockedPin==='99999999'?'00000000':'99999999';
 for(let i=0;i<5;i++)assert.equal(await P.useParentChallenge(req,email,locked.challenge,wrong),null,'bad code');
 assert.equal(await P.useParentChallenge(req,email,locked.challenge,lockedPin),null,'correct code locked after five guesses');
 process.env.PARENT_PREMIUM_TEST_MAILBOX='expiry@example.test';
 const expired=await P.issueParentChallenge(req,'expiry@example.test');
 db.delete('sona:parent:premium:v1:test:challenge:'+expired.challenge); // simulated Redis TTL.
 assert.equal(await P.useParentChallenge(req,'expiry@example.test',expired.challenge,out.at(-1).text.match(/\b\d{8}\b/)[0]),null);
 process.env.PARENT_PREMIUM_TEST_MAILBOX='fail@example.test';
 failKv=true;
 await assert.rejects(P.issueParentChallenge(req,'fail@example.test'));
 failKv=false;
 process.env.PARENT_PREMIUM_TEST_MAILBOX=email;

 assert.equal(await P.parentPremiumStatus(owner.account),false,'no checkout has granted access');
 process.env.PARENT_PREMIUM_SELL='off';
 let rendered=await landing.GET();
 assert.equal(rendered.headers.get('cache-control'),'no-store, max-age=0');
 assert.equal(rendered.headers.get('x-robots-tag'),'noindex, nofollow');
 let html=await rendered.text();
 const directives = Object.fromEntries(rendered.headers.get('content-security-policy').split(';')
   .map(part => part.trim().split(/\s+/)).filter(parts => parts[0])
   .map(([name, ...values]) => [name, values]));
 assert.deepEqual(directives['default-src'], ["'none'"]);
 assert.deepEqual(directives['script-src'] ?? directives['default-src'], ["'none'"]);
 for (const kind of ['img-src','font-src','style-src']) assert.deepEqual(directives[kind], ["'self'"], kind);
 for (const artwork of ['slice','piano','echo']) {
   const asset='/assets/site/'+artwork+'.webp';
   assert.ok(html.includes('src="'+asset+'"'), 'parent page uses original '+artwork+' artwork');
   assert.ok(fs.statSync('public'+asset).size > 0, 'referenced artwork exists');
 }
 assert.doesNotMatch(html, /data:image\/webp;base64,/i);
 assert.match(html, /<details\b[^>]*>\s*<summary\b[^>]*>[\s\S]+?<\/summary>[\s\S]+?<\/details>/i, 'accessible FAQ with a native disclosure');
 assert.match(html, /\$27\b/);
 assert.match(html, /\$59\.99\b/);
 assert.match(html,/55% off/);
 assert.doesNotMatch(html, /\bSona Pro\b|\bcaseload\b|\bcountdown\b|\bends tonight\b/i, 'family offer carries its own terms');
 assert.doesNotMatch(html,/\$32\.99/);
 assert.match(html,/type="button" disabled aria-describedby="checkout-status"/);
 assert.doesNotMatch(html, /parent-premium\.html\?checkout=1|checkout\.stripe\.com/);
 assert.deepEqual(await P.createParentCheckout(owner),{closed:true});
 assert.equal(createCalls,0);
 process.env.PARENT_PREMIUM_SELL='on';
 const stage=process.env.PARENT_PREMIUM_APP_ORIGIN;
 delete process.env.PARENT_PREMIUM_APP_ORIGIN;
 assert.equal(P.parentCheckoutStartUrl(),null,'sale needs explicit app origin');
 process.env.PARENT_PREMIUM_APP_ORIGIN='https://sona-staging.example.test/path';
 assert.equal(P.parentCheckoutStartUrl(),null,'app origin cannot contain a path');
 process.env.PARENT_PREMIUM_APP_ORIGIN='http://sona-staging.example.test';
 assert.equal(P.parentCheckoutStartUrl(),null,'app origin requires HTTPS');
 process.env.PARENT_PREMIUM_APP_ORIGIN=stage;
 assert.equal(P.parentCheckoutStartUrl(),'https://sona-staging.example.test/parent-premium.html?checkout=1');
 html=await (await landing.GET(new Request('https://speaksona.com/parents/lifetime?origin=https://evil.example'))).text();
 assert.equal((html.match(/href="https:\/\/sona-staging\.example\.test\/parent-premium\.html\?checkout=1"/g)||[]).length,2);
 assert.doesNotMatch(html,/evil\.example|@@CHECKOUT_STATUS@@/);
 const from=process.env.PARENT_PREMIUM_ACCESS_MAIL_FROM;
 delete process.env.PARENT_PREMIUM_ACCESS_MAIL_FROM;
 assert.equal(P.parentCheckoutStartUrl(),null,'sale closes without access email configuration');
 process.env.PARENT_PREMIUM_ACCESS_MAIL_FROM=from;
 const end=process.env.PARENT_PREMIUM_SALE_END_ISO;
 process.env.PARENT_PREMIUM_SALE_END_ISO=new Date(Date.now()+60_000).toISOString();
 assert.equal(P.parentCheckoutStartUrl(),null,'sale closed without time for a valid Stripe session');
 process.env.PARENT_PREMIUM_SALE_END_ISO=end;
 await P.createParentCheckout(owner);
 assert.equal(createCalls,1);
 assert.deepEqual(lastCreate.p.line_items,[{price:id,quantity:1}]);
 assert.equal(lastCreate.p.mode,'payment');
 assert.equal(lastCreate.p.customer_email,email);
 assert.equal(new URL(lastCreate.p.cancel_url).searchParams.get('checkout'),'1','return canceled buyer to checkout');
 assert.equal(new URL(lastCreate.p.cancel_url).searchParams.get('cancelled'),'1');
 assert.equal(lastCreate.p.client_reference_id,owner.account);
 assert.match(lastCreate.o.idempotencyKey,/^sona-parent-/);
 await P.createParentCheckout(owner);
 assert.equal(createCalls,1,'second checkout opens same valid session');
 assert.equal(await P.parentPremiumStatus(owner.account),false,'checkout creation is not payment');
 const payload=JSON.stringify({id:'evt_test',livemode:false,type:'checkout.session.completed',data:{object:{id:cs,metadata:lastCreate.p.metadata}}});
 const secret=process.env.PARENT_PREMIUM_STRIPE_WEBHOOK_SECRET;
 const sig=real.webhooks.generateTestHeaderString({payload,secret});
 const falseSig=real.webhooks.generateTestHeaderString({payload,secret:'whsec_wrong'});
 assert.equal(await P.parentWebhook(payload,falseSig),'invalid');
 assert.equal(await P.parentPremiumStatus(owner.account),false,'bad webhook cannot grant');
 unpaid=true;
 assert.equal(await P.parentWebhook(payload,sig),'ok');
 assert.equal(await P.parentPremiumStatus(owner.account),false,'unpaid Stripe session cannot grant');
 assert.equal(providerRequests.length,0,'no email for unsigned or unpaid event');
 unpaid=false;
 recipient='other@example.test';
 await assert.rejects(P.parentWebhook(payload,sig),'mismatched paid session recipient rejected');
 assert.equal(providerRequests.length,0,'no email to unrelated mailbox');
 assert.equal(await P.parentPremiumStatus(owner.account),true,'recipient mismatch does not take away a verified paid grant');
 recipient=undefined;
 providerFail=true;
 await assert.rejects(P.parentWebhook(payload,sig),'retry when mail provider refused');
 assert.equal(providerAccepted.size,0);
 providerFail=false;
 mailWriteFail=true;
 await assert.rejects(P.parentWebhook(payload,sig),'retry when payment accepted but email state save fails');
 assert.equal(providerAccepted.size,1);
 mailWriteFail=false;
 assert.equal(await P.parentWebhook(payload,sig),'ok');
 assert.equal(await P.parentWebhook(payload,sig),'ok');
 assert.equal(providerRequests.length,3,'recorded sent receipt blocks duplicate provider calls');
 assert.equal(providerAccepted.size,1,'same provider idempotency key prevents duplicate delivery');
 const delivered=[...providerAccepted.values()][0];
 assert.deepEqual(delivered.to,[email]);
 assert.match(delivered.text,/Open Sona Speech on your iPhone or iPad/);
 assert.match(delivered.text,/request a fresh sign-in code/);
 assert.doesNotMatch(delivered.text,/\b\d{8}\b|https?:\/\//,'no credentials or web sign-in sent');
 const stale='sona:parent:premium:v1:test:access-email-v1:pi_delayed';
 db.set(stale,String(Date.now()-25*3600000));
 await assert.rejects(A.sendPaidParentAccess(kvCmd,'sona:parent:premium:v1:test:','pi_delayed',email,A.accessMailConfig(),fakeFetch),'unknown delayed delivery requires reconciliation');
 assert.equal(providerRequests.length,3,'no blind resend past provider dedupe window');
 assert.equal(db.get('sona:parent:premium:v1:test:paid:'+owner.account).size,1,'duplicate event safe');
 assert.equal(await P.parentPremiumStatus(owner.account),true,'same verified mailbox has paid access');
 assert.equal(await P.parentPremiumStatus('c'.repeat(64)),false,'different account isolated');
 refund=true;
 assert.equal(await P.parentPremiumStatus(owner.account),false,'refund removes grant');
 refund=false;
 const restore=await P.issueParentChallenge(req,email);
 const secondToken=await P.useParentChallenge(req,'Parent@example.test',restore.challenge,out.at(-1).text.match(/\b\d{8}\b/)[0]);
 assert.notEqual(secondToken,sessionToken);
 const second=await P.parentAccount(secondToken);
 assert.equal(second.account,owner.account);
 assert.equal(await P.parentPremiumStatus(second.account),true,'fresh device with same verified mailbox restores durable grant');
 assert.ok((await P.issueParentChallenge(req,email)).throttled,'mailbox rate limit enforced across devices');
 await P.forgetParentDevice(sessionToken);
 assert.equal(await P.parentAccount(sessionToken),null,'signed out token no longer works');
 process.env.PARENT_PREMIUM_TEST_MAILBOX='parent2@example.test';
 const again=await P.issueParentChallenge(req,'Parent2@example.test');
 const another=await P.useParentChallenge(req,'parent2@example.test',again.challenge,out.at(-1).text.match(/\b\d{8}\b/)[0]);
 const buyer = await P.parentAccount(another);
 assert.equal(buyer.address,'parent2@example.test');

 // Keep Stripe's original create request outstanding while the buyer returns later.
 // Only a session durably published for this buyer may ever be handed to a browser.
 const now = Date.now();
 process.env.PARENT_PREMIUM_SALE_END_ISO = new Date(now + 5*3600000).toISOString();
 let releaseFirst, firstSent;
 const sent = new Promise(resolve => { firstSent=resolve; });
 const late = new Promise(resolve => { releaseFirst=resolve; });
 createCheckout = async () => {
   firstSent();
   await late;
   return {id:'cs_test_late',url:'https://checkout.stripe.com/c/pay/late'};
 };
 const first = P.createParentCheckout(buyer,now);
 await sent;
 const originalKey = lastCreate.o.idempotencyKey;
 createCheckout = async () => { throw new Error('provider response interrupted'); };
 await assert.rejects(P.createParentCheckout(buyer,now+60000), /interrupted/);
 assert.equal(lastCreate.o.idempotencyKey,originalKey,'retry interrupted call with identical Stripe key');
 createCheckout = async () => ({id:'cs_test_recovered',url:'https://checkout.stripe.com/c/pay/recovered'});
 const recovered = await P.createParentCheckout(buyer,now+40*60000);
 releaseFirst();
 const lateResult = await first;
 assert.equal(recovered.url,'https://checkout.stripe.com/c/pay/recovered','recover an unsent checkout later that hour');
 assert.notEqual(lastCreate.o.idempotencyKey,originalKey);
 assert.ok(lastCreate.p.expires_at >= Math.floor((now+40*60000)/1000)+1800);
 assert.ok(!lateResult.url,'late response cannot expose a superseded payable session');
 assert.equal(db.get('sona:parent:premium:v1:test:pending:'+buyer.account),'cs_test_recovered');
 const afterRecovered=createCalls;
 checkoutStatus.set('cs_test_recovered','complete');
 assert.deepEqual(await P.createParentCheckout(buyer,now+41*60000),{processing:true},'paid checkout waits for webhook');
 assert.equal(createCalls,afterRecovered);
 checkoutStatus.set('cs_test_recovered','expired');
 createCheckout = async () => ({id:'cs_test_next',url:'https://checkout.stripe.com/c/pay/next'});
 assert.equal((await P.createParentCheckout(buyer,now+100*60000)).url,'https://checkout.stripe.com/c/pay/next','expired session opens a new checkout');
 assert.equal(createCalls,afterRecovered+1);
 assert.equal(await P.parentPremiumStatus(buyer.account),false,'creation, retry and cancellation give zero paid access');
 console.log('PASS: signed Stripe test event, invalid signature, exact amount/one-time SKU, idempotency, refund revocation, mailbox isolation, once-only challenge, attempts, expiry, configuration gate, logout; paid/unpaid recipient checks, access-email failure/retry, durable delivery dedupe, expired replay window, no credential or web link; approved marketing page, gating, origin/query isolation');
})().catch(e=>{console.error(e);process.exitCode=1;});
