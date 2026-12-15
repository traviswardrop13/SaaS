// Private staging operator. A dry check reads a fictional brief only. A paid
// run calls the same server writer and budget ledger with an operator actor.
// No subscriptions, child profiles, distribution tokens or shelf writes.
import { readFileSync, openSync, writeFileSync, closeSync, unlinkSync } from "node:fs";
import Module, {createRequire} from "node:module";
import {fileURLToPath,pathToFileURL} from "node:url";
const local=createRequire(import.meta.url);
const original=local("../public/studio-original.js"), catalog=local("../public/studio-catalog.json");
const usage="node scripts/studio-author.mjs brief.json [--live-usd MAX --out project.json]\nnode scripts/studio-author.mjs --check-project project.json";
class Stop extends Error {}

// Private CLI runs outside Next. Resolve the project's @ alias only for its
// checked-in server modules. No request or manuscript is ever a module.
export function connect() {
  if(typeof Module.registerHooks!=="function") throw new Stop("Use Node 24 with development dependencies installed.");
  const root=new URL("../",import.meta.url).href;
  const ts=local("typescript");
  const hooks=Module.registerHooks({
    resolve(name,ctx,next) {
      if(ctx.parentURL?.startsWith(root+"lib/") && /^@\/(lib|public)\/[a-zA-Z0-9.-]+$/.test(name)) {
        return next(fileURLToPath(root+name.slice(2)+(name.startsWith("@/lib/")?".ts":"")),ctx);
      }
      return next(name,ctx);
    },
    load(url,ctx,next) {
      if(!url.startsWith(root+"lib/") || !url.endsWith(".ts"))return next(url,ctx);
      const content=readFileSync(fileURLToPath(url),"utf8");
      const compilerOptions={module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,esModuleInterop:true};
      return {source:ts.transpileModule(content,{compilerOptions}).outputText,format:"commonjs",shortCircuit:true};
    }
  });
  try {
    return {writer:local("../lib/studioOriginal.ts"),release:()=>hooks.deregister()};
  } catch(err) {
    hooks.deregister();
    throw err;
  }
}

function assessment(project) {
  const {kind,sound,length,manuscript}=project;
  const brief={kind,sound,length,idea:"Test this project."};
  if(!original.validate(brief,catalog))throw new Stop("Invalid type, sound or path length.");
  const result=local("../public/studio-playtest.js").audit(brief,manuscript,catalog);
  const {summary:s}=result;
  if(!result.valid){
    const problem=result.levels.find(l=>!l.wordPresent);
    if(problem) throw new Stop("Check the assigned word on scene "+problem.page+".");
    throw new Stop("Invalid manuscript. Check title, words, choices and scene programs.");
  }
  const lines=[s.scenes+" scenes · "+s.distinctArt+" distinct illustrations"];
  if(result.book)lines.push("Story paths  "+(result.book.divergent?"different":"similar")+
    " · Ending text  "+(result.book.distinctEndings?"different":"similar"));
  else {
    lines.push(s.distinctGameplay+" verified gameplay patterns · "+s.totalMoves+" winning inputs");
    for(const l of result.levels){
      const warnings=[];
      if(l.sameGameplayAs)warnings.push("similar to round "+l.sameGameplayAs);
      if(l.deadEnds || l.softLocks)warnings.push("possible stuck route");
      if(l.overlapPairs.length)warnings.push("overlapping controls");
      if(l.unused.length)warnings.push("check inactive controls");
      if(l.truncated)warnings.push("partial search");
      lines.push("Round "+l.page+"  "+l.winningMoves.length+" winning inputs"+(warnings.length?" · "+warnings.join(", "):""));
    }
  }
  lines.push("Advisory only. Check the artwork, words and interactions yourself.");
  return lines.join("\n");
}

function offlineReview(path) {
  if(!path.endsWith(".json"))throw new Stop(usage);
  let doc;
  try {
    const bytes=readFileSync(path);
    if(!bytes.length||bytes.length>=128*1024)throw Error();
    doc=JSON.parse(bytes);
    if(!doc || Object.keys(doc).sort().join(",")!=="kind,length,manuscript,sound")throw Error();
  } catch {throw new Stop("Use a Sona project JSON file smaller than 128 KB.");}
  return "Offline playtest. No model or storage call.\n"+assessment(doc);
}

export async function authorProject(args) {
  if(args.length===1 && args[0]==="--help")return usage;
  if(args.length===2 && args[0]==="--check-project")return offlineReview(args[1]);
  const live=args.length===5 && args[1]==="--live-usd" && args[3]==="--out";
  if((!live && args.length!==1) || !args[0]?.endsWith(".json")) throw new Stop(usage);
  let brief;
  try {
    const bytes=readFileSync(args[0]);
    if(bytes.length>65536) throw Error();
    brief=JSON.parse(bytes);
    if(!original.validate(brief,catalog)) throw Error();
  } catch { throw new Stop("Invalid JSON brief. Use an anonymous idea, game or book, sound, length and optional prior manuscript."); }
  const words=original.words(brief,catalog);
  const label=brief.kind+" · "+brief.sound+" · "+(brief.previous?"revision":"new project");
  if(!live) return "Offline format check passed. No model or storage call.\n"+label+"\nWord order  "+words.join(", ")+
    "\nVerify the file contains only fictional details before any paid staging run.";
  const env=process.env,cap=args[2],dest=args[4];
  if(env.SONA_STUDIO_OPERATOR!=="staging" || env.VERCEL || env.NODE_ENV==="production" ||
     !/^(?:0|[1-9]\d{0,2})(?:\.\d{1,6})?$/.test(cap) || !(Number(cap)>0 && Number(cap)<=100) ||
     cap!==env.SONA_STUDIO_ORIGINAL_MAX_USD || !dest.endsWith(".json")) {
    throw new Stop("Use isolated local staging. The approved USD cap must exactly match the per-build setting and --out needs a new JSON file.");
  }
  const {writer,release}=connect();
  let handle, keep=false;
  try {
    if(!writer.originalsReady()) throw new Stop("Staging writer is disabled or unconfigured. No model call.");
    try {handle=openSync(dest,"wx",0o600);}
    catch {throw new Stop("Choose a writable, unused output filename. No model call.");}
    const result=await writer.generateOriginal(brief,"operator:staging");
    if(!result.ok) throw new Stop("No export. "+result.error+" Check the cost ledger before retrying.");
    const manuscript=original.manuscript(result.activity);
    if(!manuscript || !original.read(result.activity,catalog)) throw new Stop("Validation failed. Check the cost ledger before retrying.");
    const {kind,sound,length}=brief;
    writeFileSync(handle,JSON.stringify({kind,sound,length,manuscript},null,2)+"\n");
    keep=true;
    const {estimatedMicros,inputTokens,outputTokens}=result.usage;
    return "Private project saved. Review every scene before use.\n"+label+
      "\nEstimated provider cost  $"+(estimatedMicros/1e6).toFixed(6)+" USD · "+inputTokens+" input and "+outputTokens+" output tokens";
  } finally {
    release();
    if(handle!==undefined) {
      closeSync(handle);
      if(!keep)unlinkSync(dest);
    }
  }
}

if(process.argv[1] && pathToFileURL(process.argv[1]).href===import.meta.url){
  try { console.log(await authorProject(process.argv.slice(2))); }
  catch(e){
    console.error(e instanceof Stop ? e.message : "Staging check failed. Inspect the ledger before another request.");
    process.exitCode=1;
  }
}
