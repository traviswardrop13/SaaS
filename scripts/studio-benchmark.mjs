// Synthetic staging only. No access to sign-in, families or publishing routes.
// Never retry a request whose charge or settlement is unknown.
import fs from "node:fs";
import path from "node:path";
import {createHash} from "node:crypto";
import {createRequire} from "node:module";
import {pathToFileURL} from "node:url";
import {performance} from "node:perf_hooks";
import {connect} from "./studio-author.mjs";
const local=createRequire(import.meta.url);
const author=local("../public/studio-original.js"), engine=local("../public/studio-script.js");
const cases=local("./studio-benchmark.json"), catalog=local("../public/studio-catalog.json");
const hash=data=>createHash("sha256").update(data).digest("hex");
const read=p=>fs.readFileSync(p,"utf8");
const serialize=value=>JSON.stringify(value,null,2)+"\n";
const save=(p,value)=>fs.writeFileSync(p,serialize(value),{flag:"wx",mode:0o600});
const help="node scripts/studio-benchmark.mjs [--check | --live-usd TOTAL --per-build-usd MAX (--out NEW_FOLDER | --resume FOLDER)]";
class Failure extends Error {}
function check(valid,message=help){ if(!valid)throw new Failure(message); }
function money(s) {
  check(typeof s==="string" && /^(?:0|[1-9]\d{0,5})(?:\.\d{1,6})?$/.test(s));
  const [whole,fraction=""]=s.split(".");
  return Number(whole+fraction.padEnd(6,"0"));
}
function validate(){
  const seen=new Set(), sounds=new Set(), formats={};
  check(cases.length===50,"Expected 50 cases.");
  for(const [i,{id,brief,category}] of cases.entries()){
    check(id===String(i+1).padStart(2,"0") && !brief.previous && !seen.has(brief.idea) &&
      ["book","coloring","game"].includes(category) && (category==="book")===(brief.kind==="book") &&
      author.request(brief,catalog),"Check the benchmark manifest.");
    seen.add(brief.idea); sounds.add(brief.sound);formats[category]=(formats[category]||0)+1;
  }
  return {total:cases.length,sounds:sounds.size,formats};
}
function summarize(config,rows,status) {
  const sum=k=>rows.reduce((s,r)=>s+r[k],0);
  const times=rows.map(r=>r.elapsedMs).sort((a,b)=>a-b);
  const percentile=n=>times[Math.ceil(n*times.length)-1]??null;
  const approved=rows.filter(r=>r.completed).length;
  return {mode:"staging",status,total:cases.length,attempted:rows.length,approved,
    rejected:rows.length-approved,calls:sum("calls"),repairs:sum("repairs"),inputTokens:sum("inputTokens"),
    outputTokens:sum("outputTokens"),estimatedMicros:sum("estimatedMicros"),allocatedMicros:sum("allocatedMicros"),
    capMicros:config.total,perBuildMicros:config.per,elapsedMs:sum("elapsedMs"),
    medianMs:percentile(.5),p95Ms:percentile(.95),
    estimatedMicrosPerApproved:approved?Math.ceil(sum("estimatedMicros")/approved):null,rows};
}
function verifyRows(config,dir,rows) {
  check(Array.isArray(rows) && rows.length<=cases.length);
  let allocated=0;
  for (const [i,row] of rows.entries()) {
    check(row.id===cases[i].id && row.settled===true && row.uncertain===false &&
      Number.isSafeInteger(row.allocatedMicros) && row.allocatedMicros>=0 &&
      row.allocatedMicros===row.estimatedMicros && row.allocatedMicros<=config.per,"Incomplete receipt. Check the staging ledger.");
    allocated+=row.allocatedMicros;
    const file=path.join(dir,row.id+".json");
    check(row.completed ? hash(read(file))===row.sha256 : !fs.existsSync(file),"A saved result changed.");
  }
  check(allocated<=config.total);
  return allocated;
}
function replace(dir,data){
  // Atomic replacement. A crash leaves either the prior hold or the settled
  // receipt. Neither state permits resubmitting an in-flight paid request.
  const temp=path.join(dir,"checkpoint.new");
  save(temp,data);
  fs.renameSync(temp,path.join(dir,"checkpoint.json"));
}
// Local configuration only. Never disclose credentials, reach a provider,
// contact a store, reserve a request, or imply a live connection was tested.
function preflight(writer,facts) {
  const e=process.env,issues=new Set();
  if(e.NODE_ENV==="production")issues.add("NODE_ENV");
  if(e.VERCEL)issues.add("VERCEL");
  if(e.SONA_STUDIO_OPERATOR!=="staging")issues.add("SONA_STUDIO_OPERATOR");
  for(const key of ["SONA_STUDIO_ENABLED","SONA_STUDIO_ORIGINALS"])if(e[key]!=="1")issues.add(key);
  for(const key of ["ANTHROPIC_API_KEY","SLP_AUTH_SECRET","SONA_STUDIO_MODEL"])if(!e[key]?.trim())issues.add(key);
  const kv=e.KV_REST_API_URL || e.KV_REST_API_TOKEN ? "KV_REST_API" : "UPSTASH_REDIS_REST";
  const endpoint=e[kv+"_URL"];
  try {
    const u=new URL(endpoint);
    if(u.protocol!=="https:" || u.username || u.password || u.search || u.hash)issues.add(kv+"_URL");
  }catch{issues.add(kv+"_URL");}
  if(!e[kv+"_TOKEN"]?.trim())issues.add(kv+"_TOKEN");
  if(!["0","1"].includes(e.SONA_STUDIO_ORIGINAL_LONG_OUTPUT??"0"))issues.add("SONA_STUDIO_ORIGINAL_LONG_OUTPUT");
  function amount(key,max) {
    let value=0;
    try {value=money(e[key]);} catch {}
    if(value<=0||value>max*1e6){issues.add(key);return null;}
    return value;
  }
  amount("SONA_STUDIO_INPUT_USD_PER_MTOK",1000);
  amount("SONA_STUDIO_OUTPUT_USD_PER_MTOK",1000);
  const per=amount("SONA_STUDIO_ORIGINAL_MAX_USD",100),daily=amount("SONA_STUDIO_ORIGINAL_DAILY_USD",100000);
  if(per&&daily&&daily<per)issues.add("SONA_STUDIO_ORIGINAL_DAILY_USD");
  function windows(key,fallback) {
    const limit=Number(e[key]??fallback);
    if(!Number.isSafeInteger(limit)||limit<=0){issues.add(key);return null;}
    return Math.ceil(facts.total/limit);
  }
  const minimumHourlyWindows=windows("SONA_STUDIO_HOURLY",12),minimumDailyWindows=windows("SONA_STUDIO_DAILY",250);
  const bounds=cases.map(row=>writer.originalFirstAttemptMicros(row.brief));
  const maxRequiredMicros=bounds.includes(null)?null:Math.max(...bounds);
  const blockedIds=cases.filter((row,i)=>per&&bounds[i]!==null&&bounds[i]>per).map(row=>row.id);
  if(blockedIds.length)issues.add("SONA_STUDIO_ORIGINAL_MAX_USD");
  if((!maxRequiredMicros||!writer.originalsReady())&&!issues.size)issues.add("writer");
  return {mode:"preflight",...facts,providerCalls:0,ready:!issues.size,issues:[...issues],
    minimumHourlyWindows,minimumDailyWindows,maxRequiredMicros,blockedIds};
}

export async function benchmark(args) {
  const facts=validate();
  if(!args.length)return {mode:"offline",...facts,providerCalls:0};
  if(args.length===1&&args[0]==="--check"){
    const {writer,release}=connect();
    try{return preflight(writer,facts);}finally{release();}
  }
  check(args.length===6 && args[0]==="--live-usd" && args[2]==="--per-build-usd" &&
    ["--out","--resume"].includes(args[4]) && args[5].trim());
  const e=process.env,total=money(args[1]),per=money(args[3]),dir=path.resolve(args[5]);
  check(e.NODE_ENV!=="production" && !e.VERCEL && e.SONA_STUDIO_OPERATOR==="staging" &&
    args[3]===e.SONA_STUDIO_ORIGINAL_MAX_USD && per>0 && per<=100000000 && total>=per &&
    total<=money(e.SONA_STUDIO_ORIGINAL_DAILY_USD),
    "Choose an isolated staging environment, the exact per-build limit and a total within its daily limit.");
  const config={total,per,fingerprint:hash(JSON.stringify([cases,e.SONA_STUDIO_MODEL,e.SONA_STUDIO_INPUT_USD_PER_MTOK,
    e.SONA_STUDIO_OUTPUT_USD_PER_MTOK,e.SONA_STUDIO_ORIGINAL_LONG_OUTPUT,
    ...["../public/studio-script.js","../public/studio-original.js","../public/studio-catalog.json","../lib/studioOriginal.ts"]
      .map(f=>hash(read(new URL(f,import.meta.url))))]))};
  const {writer,release}=connect();
  let lock,locked=false;
  try{
    const report=preflight(writer,facts);
    check(report.ready,"Check staging settings before running: "+report.issues.join(", ")+". No model call.");
    if(args[4]==="--out")fs.mkdirSync(dir,{mode:0o700});
    check(fs.lstatSync(dir).isDirectory(),"Expected a private results folder.");
    lock=path.join(dir,"running.lock");
    save(lock,{pid:process.pid});locked=true;
    let rows=[],status="complete";
    if(args[4]==="--resume"){
      const prev=JSON.parse(read(path.join(dir,"checkpoint.json")));
      check(JSON.stringify(prev.config)===JSON.stringify(config),"The test, writer configuration or spending limits changed.");
      check(!prev.pending && prev.summary.status!=="uncertain","Unconfirmed spend. Check the staging ledger first.");
      rows=prev.summary.rows;
    }
    let allocated=verifyRows(config,dir,rows);
    function checkpoint(pending=null){
      const summary=summarize(config,rows,status);
      replace(dir,{config,pending,summary});
      return summary;
    }
    for(const {id,brief,category} of cases.slice(rows.length)){
      if(allocated+per>total){status="budget";break;}
      const file=path.join(dir,id+".json");
      check(!fs.existsSync(file),"A project file already exists.");
      status="running";checkpoint({id,heldMicros:per});
      const start=performance.now();
      let receipt;
      const result=await writer.generateOriginal(brief,"operator:staging",r=>{receipt=r;});
      const elapsedMs=Math.round(performance.now()-start);
      if(!receipt){
        // An exhausted quota returns before any model call. Resumption runs
        // the same case after the quota reopens using the same actor.
        status=result.status===429?"limited":"unavailable";
        break;
      }
      const row={id,category,elapsedMs,...receipt,httpStatus:result.ok?200:result.status};
      const unknown=!receipt.settled || receipt.uncertain;
      row.allocatedMicros=unknown?Math.max(per,receipt.estimatedMicros):receipt.estimatedMicros;
      if(result.ok) {
        const {kind,sound,length}=brief;
        const manuscript=author.manuscript(result.activity);
        check(manuscript && author.read(result.activity,catalog),"Invalid delivered activity. Verify the ledger.");
        const project={kind,sound,length,manuscript};
        row.sceneCount=manuscript.pages.length;
        row.customScenes=manuscript.pages.filter(p=>/^draw /m.test(p.script)).length;
        row.controlTypes=kind==="game"?[...new Set(manuscript.pages.flatMap(p=>Array.from(p.script.matchAll(/^on (tap|swipe|drop) /gm),m=>m[1])))]:[];
        row.partialSearches=kind==="game"?manuscript.pages.filter(p=>engine.playability(p.script).status==="partial").length:0;
        row.sha256=hash(serialize(project));
        save(file,project);
      }
      allocated+=row.allocatedMicros;
      rows.push(row);
      const finished=result.ok||result.status===422;
      status=unknown?"uncertain":finished?(rows.length===facts.total?"complete":"running"):
        result.status===429?"limited":"unavailable";
      checkpoint();
      if(status!=="running")break;
    }
    return checkpoint();
  } finally {
    release();
    if(locked) fs.unlinkSync(lock);
  }
}
if(process.argv[1] && pathToFileURL(process.argv[1]).href===import.meta.url){
  try {
    if(process.argv[2]==="--help")console.log(help);
    else {
      const {rows,...summary}=await benchmark(process.argv.slice(2));
      console.log(serialize(summary));
      if(summary.mode==="staging" && summary.status!=="complete" ||
         summary.mode==="preflight" && !summary.ready)process.exitCode=2;
    }
  } catch(e) {
    console.error(e instanceof Failure?e.message:"Cannot finish this run. Check the folder and ledger before resuming.");
    process.exitCode=1;
  }
}
