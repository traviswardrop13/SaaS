/**
 * node connect-copilot.mjs standalone.html review.html
 * Input is a local copy produced by scripts/preview-studio-copilot.mjs.
 * No project files, npm dependencies, network or account are required.
 */
import {readFileSync,writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
const [input,output] = process.argv.slice(2);
if (!input || !output || !/\.html$/i.test(input) || !/\.html$/i.test(output) || resolve(input)===resolve(output)) {
  throw Error('Supply distinct input and output .html paths.');
}
let html = readFileSync(input,'utf8');
if (!html.includes('Sona Studio · Offline clinician preview') ||
    !html.includes("connect-src 'none'") || !html.includes('sample-recipient-') ||
    !html.includes('window.SonaBrief.guided(body.brief,window.catalog,id)') || html.includes('sona-review-week-v1')) {
  throw Error('Use an unmodified, offline Weekly Copilot sample generated from the matching web snapshot.');
}
// Fail closed if a future revision changes any of the adapter hooks.
function once(before,after) {
  const at=html.indexOf(before);
  if(at<0 || html.indexOf(before,at+1)!==-1) throw Error('Offline adapter changed near '+before.slice(0,45));
  html=html.slice(0,at)+after+html.slice(at+before.length);
}
const css=`
main .sample-card,.cp-successPanel .sample-card {
  box-sizing:border-box;max-width:100%;width:100%;background:#eff8f6;color:#152f41;
  display:grid;gap:9px;align-items:start;border:1px solid #b8dcd4;border-radius:16px;
  text-align:left;padding:17px;margin:14px 0;overflow-wrap:anywhere;
}
.cp-successPanel .sample-card{max-width:490px;margin:4px 0}
.sample-card .sample-label{font:750 20px/1.15 "Baloo 2",system-ui;color:#0d4f53}
.sample-card .sample-label::before{content:"";display:inline-block;width:10px;height:10px;border-radius:50%;background:#08a68f;margin-right:8px}
.sample-card .sample-how,.sample-card .sample-state{margin:0;font:500 14px/1.5 system-ui;color:#345565}
.sample-card .sample-how b{color:#163846}
.sample-card .sample-state{font-size:13px}
main .sample-card button,.cp-dialog .sample-card button {
  cursor:pointer;border:0;border-radius:12px;color:#fff;background:#086c6e;width:fit-content;
  max-width:100%;min-height:46px;padding:11px 16px;font:700 15px/1.35 system-ui;
  display:flex;align-items:center;justify-content:center;gap:10px;text-align:center;white-space:normal;
}
.sample-card button::before{content:"↓";font:700 21px/1 system-ui;border-bottom:2px solid currentColor;display:block;flex:none}
.sample-card button:enabled:hover{background:#084f5b}
.sample-card button:focus-visible{outline:3px solid #c47418;outline-offset:4px}
main .sample-card button:disabled,.cp-dialog .sample-card button:disabled{background:#d5e6e4;color:#43585d;cursor:default;opacity:1}
@media(max-width:530px){
  body main{margin:0;border-radius:0;padding:20px}
  body main #single{display:block;margin-top:8px}
  .cp-dialog .cp-successPanel{padding:0}
  .cp-successPanel .sample-card{padding:12px}
  main .sample-card button,.cp-dialog .sample-card button{width:100%;padding:11px 8px;font-size:14px;gap:6px}
}
`;
// Executed only inside the offline adapter's closure. None of its private
// shelf identities, pointers or actions are attached to the global object.
function sampleBridge(roster,shelves,recipients,byId) {
  'use strict';
  const catalog=window.catalog, brief=window.SonaBrief;
  const tags=new Set(catalog.interests.map(t=>t.tag));
  const heroes=new Set(['auto',...catalog.interests.map(t=>t.buddy)]);
  const sounds=new Set(Object.keys(catalog.words));
  const engines=new Set(Object.keys(brief.engineNames));
  const {rewards,obstacles}=brief.sceneOptions;
  const published=new WeakMap();
  function safe(condition){
    if(!condition)throw Error('Invalid sample plan');
  }
  function one(value,allowed){
    safe(typeof value==='string' && allowed.includes(value));
    return value;
  }
  // Copy only the fields in StudioBrief. Do not serialize any request,
  // login, generated activity, proof, draft text, titles, dates or IDs.
  function copy(b){
    safe(b && typeof b==='object' && !Array.isArray(b));
    safe(sounds.has(b.sound) && [4,6].includes(b.length));
    safe(Number.isInteger(b.revision) && b.revision>=0 && b.revision<=99);
    safe(Array.isArray(b.interests) && b.interests.length>=1 && b.interests.length<=5 &&
      new Set(b.interests).size===b.interests.length && b.interests.every(t=>tags.has(t)));
    const result={
      kind:one(b.kind,['book','game']),
      play:one(b.play,['world','find','sequence','match','build','trail','race','color']),
      sound:b.sound,tone:one(b.tone,['calm','adventure','silly']),length:b.length,
      interests:Array.from(b.interests),revision:b.revision
    };
    const custom=['world','build','trail','race','color'].includes(b.play);
    safe(!custom || b.kind==='game');
    if(custom){
      const d=b.design;
      safe(d && heroes.has(d.hero));
      result.design={hero:d.hero,
        difficulty:one(d.difficulty,['easy','regular','tricky']),
        vehicle:one(d.vehicle,['rover','rocket','sub','train','plane','boat']),
        mission:one(d.mission,['rescue','deliver','explore']),
        palette:one(d.palette,['sunset','lagoon','mint','berry'])};
    }else safe(b.design===undefined);
    if(b.engines!==undefined){
      safe(b.play==='world' && Array.isArray(b.engines) && b.engines.length>=1 &&
        b.engines.length<=b.length && b.engines.every(id=>engines.has(id)));
      result.engines=Array.from(b.engines);
    }
    if(b.rules!==undefined){
      safe(b.play==='world' && b.rules && typeof b.rules==='object' && !Array.isArray(b.rules));
      const r=b.rules, rules={};
      if(r.goal!==undefined){safe([2,3,4,5].includes(r.goal));rules.goal=r.goal;}
      if(r.reward!==undefined)rules.reward=one(r.reward,rewards);
      if(r.obstacle!==undefined)rules.obstacle=one(r.obstacle,obstacles);
      safe(Object.keys(rules).length>0);
      result.rules=rules;
    }
    return result;
  }
  function current(){
    const f=roster[Number(byId('person').value)];
    return f && {key:f.cid||f.inv,recipient:f.recipient};
  }
  function plansFor(f){
    safe(f && f.recipient===recipients[f.key]);
    const shelf=shelves[f.key];
    safe(Array.isArray(shelf) && shelf.length<=8);
    // The adapter prepends. The exchange format is oldest publication first.
    return shelf.slice().reverse().map(activity=>{
      const entry=published.get(activity);
      safe(entry && entry.key===f.key);
      return copy(entry.plan);
    });
  }
  function element(parent,tag,style,text){
    const node=document.createElement(tag);
    node.className=style;
    if(text)node.textContent=text;
    parent.appendChild(node);
    return node;
  }
  function card(parent,selection,suffix){
    const section=element(parent,'section','sample-card');
    section.setAttribute('aria-label','Sample week for Mac');
    element(section,'div','sample-label','Play on your Mac');
    const state=element(section,'p','sample-state');
    state.setAttribute('role','status');
    const button=element(section,'button','sample-download','Download sample week');
    button.type='button';
    button.id='sampleDownload'+suffix;
    const tip=element(section,'p','sample-how','In Sona Worlds for Mac, choose ');
    element(tip,'b','','Open sample week');
    tip.appendChild(document.createTextNode(' and select the downloaded JSON file.'));
    function refresh(){
      button.disabled=true;
      try {
        const n=plansFor(selection()).length;
        state.textContent=n===0?'Send activities to this sample shelf to enable the download.':
          n+(n===1?' published activity':' published activities')+' · Only the game and book settings are included.';
        button.disabled=n===0;
      } catch {state.textContent='Reopen a sample family and try again.';}
    }
    button.onclick=function(){
      let url,anchor;
      try{
        const plans=plansFor(selection());
        if(!plans.length){refresh();return;}
        const json=JSON.stringify({format:'sona-review-week-v1',plans:plans});
        const data=new Blob([json],{type:'application/json'});
        safe(data.size<=8192);
        url=URL.createObjectURL(data);
        anchor=document.createElement('a');
        anchor.href=url;
        anchor.download='sona-sample-week.json';
        anchor.hidden=true;
        section.appendChild(anchor);
        anchor.click();
        state.textContent='Look for sona-sample-week.json in your downloads.';
      } catch {
        state.textContent='Couldn’t save this sample. Allow downloads in this browser and try again.';
      } finally {
        if(anchor)anchor.remove();
        if(url)setTimeout(()=>URL.revokeObjectURL(url),15000);
      }
    };
    refresh();
    return refresh;
  }
  const refresh=card(byId('samplePanel'),current,'');
  byId('person').addEventListener('change',refresh);
  return {
    copy,refresh,
    record(key,activity,plan){published.set(activity,{key,plan});refresh();},
    show(panel,ref){
      const f={key:ref.cid||ref.inv,recipient:ref.recipient};
      card(panel,()=>f,'Sent');
    }
  };
}
once('</style></head>',css+'</style></head>');
const selector='<button id="single">Open Studio</button>';
once(selector,selector+'<div id="samplePanel"></div>');
once('  function api(body) {','  var exchange=('+sampleBridge.toString()+')(roster,shelves,recipients,byId);\n  function api(body) {');
const remove='if (body.action==="remove") shelves[key]=shelf=shelf.filter(function (a) { return a.id!==body.id; });';
once(remove,remove+'\n    if (body.action==="remove") exchange.refresh();');
const create='var activity=window.SonaBrief.guided(body.brief,window.catalog,id);';
once(create,'var plan;\n      try { plan=exchange.copy(body.brief); } catch (_) { return {ok:false,status:400,error:"Check this sample’s activity settings."}; }\n      '+create);
once('proofs[proof]={key:key,activity:activity,expires:', 'proofs[proof]={key:key,activity:activity,plan:plan,expires:');
once('shelf.unshift(item.activity);','shelf.unshift(item.activity);\n      exchange.record(key,item.activity,item.plan);');
once('var adapter={catalog:window.catalog,art:window.art,request:', 'var adapter={catalog:window.catalog,art:window.art,sampleWeek:exchange.show,request:');
const success='button(message,"Preview again","secondary",function () { day.turn=0; workspace("review"); });';
once(success,success+'\n      if (done(family) && adapter.sampleWeek) adapter.sampleWeek(message,family.ref);');
writeFileSync(output,html);
console.log('Wrote self-contained Copilot with sample week download',output);
