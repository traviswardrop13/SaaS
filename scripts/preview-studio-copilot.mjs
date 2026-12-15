// Run with node scripts/preview-studio-copilot.mjs /tmp/Sona-Weekly-Copilot.html
// Uses the production composer, art and planner. Only the in-memory test
// adapter below supplies access, drafts and shelves. No credentials needed.
import {readFileSync,writeFileSync} from "node:fs";
import {fileURLToPath} from "node:url";
import path from "node:path";
const dir=fileURLToPath(new URL("../public/",import.meta.url));
const output=process.argv[2] && path.resolve(process.argv[2]);
if (!output || !output.endsWith(".html") || output.startsWith(dir)) {
  throw Error("Supply an .html output path outside public/");
}
const load=name=>readFileSync(path.join(dir,name),"utf8");
const data=(name,mime)=>"data:"+mime+";base64,"+readFileSync(path.join(dir,name)).toString("base64");
const assets={};
const add=name=>assets[name]=data("assets/crafted/"+name+".webp","image/webp");
for(const name of ["echo-wave","echo-think","echo-cheer"]) add(name);
for(const buddy of ["bee","bunny","cat","dino","dragon","fox","frog","lion","octopus","panda","penguin","unicorn"]) {
  for(const pose of ["rest","peek","cheer"]) add("buddy-"+buddy+"-"+pose);
}
for(const scene of ["space","jungle","beach","candy","forest","mountain","sea","sky","snow"]) add("customize-"+scene+"-v2");
const inline=json=>JSON.stringify(json).replaceAll("<","\\u003c");
const script=src=>"<script>"+src.replace(/<\/script/gi,"<\\/script")+"</script>";
const original=load("studio-dashboard.js");
const editor=original.replace('img.src = "/assets/crafted/" + asset + ".webp";','img.src = window.crafted[asset];');
if (editor===original) throw Error("Studio artwork path changed. Update offline packaging.");
const font=data("fonts/baloo2.woff2","font/woff2");
function boot() {
  "use strict";
  var byId=function (name) { return document.getElementById(name); };
  byId("wave").src=window.crafted["echo-wave"];
  var names=["Arctic Fox","Cedar Bay","Dune Bug","Golden Finch","Blue Heron","Pink Pearl","Happy Wombat","River Otter","Green Gecko","Red Panda","Sky Lark","Star Whale"];
  var interests=[["dinosaurs","space"],["ocean","boats"],["baking","pizza"],["sports","skating"],["gardens","bees"],
    ["robots","science"],["cats","puppies"],["rainbows","fairies"],["soccer","basketball"],["construction","trucks"],["music","guitars"],["unicorns","magic"]];
  var sounds=["R","S","SH","K","TH","L"];
  var roster=Array.from({length:36},function (_,i) {
    var family={label:names[i%12]+" "+(Math.floor(i/12)+1),username:"sample"+(1001+i),
      sounds:[sounds[i%6]],locked:true,assigned:true,position:"i",interests:interests[i%12],selected:i===0};
    if (i%5===1) family.inv="pending"+i;
    else family.cid="active"+i;
    if (i===2) family.customWords=true;
    if (i===3) { family.locked=family.assigned=false; family.sounds=[]; family.interests=[]; }
    if (i===4) family.sounds=["L","R"];
    if (i===5) family.position="f";
    return family;
  });
  var shelves=Object.create(null),recipients=Object.create(null),proofs=Object.create(null),serial=0;
  roster.forEach(function (f,i) {
    var key=f.cid || f.inv;
    recipients[key]=f.recipient="sample-recipient-"+i;
    shelves[key]=[];
    var opt=document.createElement("option");
    opt.value=String(i);
    opt.textContent=f.label+" · "+f.username;
    byId("person").appendChild(opt);
  });
  function api(body) {
    var key=body.cid || body.inv;
    if (!key || !!body.cid===!!body.inv || !shelves[key]) return {ok:false,status:404};
    if (body.recipient!==recipients[key]) return {ok:false,status:409,error:"Reopen the sample family."};
    var shelf=shelves[key];
    var access=!byId("limited").checked;
    if (body.action==="remove") shelves[key]=shelf=shelf.filter(function (a) { return a.id!==body.id; });
    if (body.action==="create" || body.action==="publish") {
      if (!access) return {ok:false,status:402};
      if (shelf.length>=8) return {ok:false,status:409,error:"This sample shelf is full."};
    }
    if (body.action==="create") {
      if (byId("retry").checked) {
        byId("retry").checked=false;
        return {ok:false,status:503,error:"Sample connection failure. Retry this draft."};
      }
      var id="sample-only-"+(++serial);
      var activity=window.SonaBrief.guided(body.brief,window.catalog,id);
      var proof="in-memory-"+serial;
      proofs[proof]={key:key,activity:activity,expires:Date.now()+1800000};
      return {ok:true,draft:proof,source:"guided",activity:activity};
    }
    if (body.action==="publish") {
      var item=proofs[body.draft];
      if (!item || key!==item.key || Date.now()>=item.expires) return {ok:false,status:400};
      shelf.unshift(item.activity);
      delete proofs[body.draft];
    }
    return {ok:true,activities:shelf.slice(),canCreate:access};
  }
  var adapter={catalog:window.catalog,art:window.art,request:function (body) {
    return new Promise(function (resolve) { setTimeout(function () { resolve(api(body)); },body.action==="list"?30:160); });
  }};
  byId("weekly").onclick=function () { window.SonaCopilot.open(roster,adapter); };
  byId("single").onclick=function () { window.SonaStudio.open(roster[Number(byId("person").value)],adapter); };
  byId("weekly").click();
}
const style=[
  '@font-face{font-family:"Baloo 2";font-style:normal;font-weight:400 800;src:url('+font+') format("woff2")}',
  'body{margin:0;font:16px/1.55 system-ui,sans-serif;color:#172d43;background:#f9f8ee}main{padding:28px clamp(18px,5vw,55px);max-width:610px;margin:4vh auto;background:#fff;border-radius:24px;box-shadow:0 8px 35px #10243514}main h1{font:800 38px/1 "Baloo 2",system-ui;margin:14px 0}main h2{font:750 24px/1.1 "Baloo 2",system-ui}main label{display:block;margin:10px 0}main button,main select{cursor:pointer;border-radius:12px;padding:12px 15px;font:600 15px system-ui;border:1px solid #b9cecb;max-width:100%}main button{background:#086d73;color:#fff}main hr{margin-block:26px;border:0;border-top:1px solid #d0e1df}main strong{color:#09676e}main img{vertical-align:middle;margin-right:8px}',
  load("studio-dashboard.css"),load("studio-copilot.css")
].join("\n");
const html=[
  "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">",
  '<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; base-uri \'none\'; connect-src \'none\'; form-action \'none\'; script-src \'unsafe-inline\'; style-src \'unsafe-inline\'; img-src data:; font-src data:; frame-src \'self\' about:">',
  "<title>Sona Studio · Offline clinician preview</title><style>"+style+"</style></head><body>",
  '<main><strong><img id="wave" width="56" height="56" alt="">Offline clinician preview</strong><h1>Weekly Copilot</h1>',
  "<p>Try a week with 36 sample families. Each family gets its own shelf. The first is selected so you can go straight to checking shelves and creating drafts.</p>",
  "<p>Use the guided creator to try games, branching books and coloring albums. Approve every day and check the family login to simulate sending. Print one plan at a time.</p>",
  '<button id="weekly">Plan the week</button><hr><h2>Inspect a sample shelf</h2>',
  '<label for="person">Family login</label><select id="person"></select> <button id="single">Open Studio</button>',
  '<p>The third sample uses custom words. The fourth needs a sound and theme. The fifth has two assigned sounds.</p>',
  '<label><input id="limited" type="checkbox"> Preview without clinician creation access</label>',
  '<label><input id="retry" type="checkbox"> Simulate a failed draft on the next request</label><hr>',
  "<p>All families are fictional. No network, AI calls, billing or live sharing. Reload to reset every sample shelf.</p></main>",
  script("window.crafted="+inline(assets)+";window.art="+inline(JSON.parse(load("studio-art.json")))+";window.catalog="+inline(JSON.parse(load("studio-catalog.json")))+";"),
  script(load("studio-brief.js")),script(editor),script(load("studio-copilot.js")),script("("+boot.toString()+")();"),
  "</body></html>"
].join("\n");
writeFileSync(output,html);
console.log("Wrote offline Copilot to "+output);
