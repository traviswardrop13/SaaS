#!/usr/bin/env node
// End-to-end graph check using the same public VM calls as the player.
// Usage: node tests/check-original-graphs.cjs /path/to/web [new-report-folder]
// No network, dependency installation, service, browser or build needed.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');

const web=path.resolve(process.argv[2]||require('./studio-web.cjs'),'public');
const examples=path.resolve(__dirname,'../Review/Originals');
const revision=path.resolve(__dirname,'../Review/Revisions/Whale.json');
const report=require.main===module ? process.argv[3] : null;
if (report) fs.mkdirSync(report);
const vm=require(path.join(web,'studio-script.js'));
const writer=require(path.join(web,'studio-original.js'));
const catalog=require(path.join(web,'studio-catalog.json'));
const read = file => JSON.parse(fs.readFileSync(file,'utf8'));
const hash = value => crypto.createHash('sha256').update(typeof value==='string'?value:JSON.stringify(value)).digest('hex');
const write = (file,value,indent=2) => {
  if (!report) return;
  const target=path.join(report,file);
  fs.writeFileSync(target+'.tmp',JSON.stringify(value,null,indent)+'\n');
  fs.renameSync(target+'.tmp',target);
};
const uuid='11111111-2222-3333-4444-555555555555';
const names=['Bakery','CloudPost','Color','Current','Loom','Moon','Reef'];
const limits={nonterminalStatesPerRound:4096,transitionsPerRound:24000,transitionsPerRun:120000};
let totalTransitions=0;
const label = e => [e.type,e.id,e.target].filter(Boolean).join(' ');
function requireValue(x,msg) { if (x===null || x===undefined) throw new Error(msg); return x; }

// These are the only mutable fields readable by VM guards. Visibility also
// controls source/target availability. A swap can import any position into a
// coordinate tested by a rule, so retain all positions when one is read.
// Fail if an unfamiliar dependency appears rather than merge it away.
function projection(script) {
  const observed=new Set(), declared=new Set(), visibility=new Set(), swaps=[];
  for (const line of script.replace(/\r\n?/g,'\n').split('\n')) {
    const normalized=line.trim().replace(/[ \t]+/g,' ');
    if (!normalized.startsWith('on ')) continue;
    const [head,guards]=normalized.split('->')[0].trim().split(' if ');
    declared.add(head.slice(3));
    const [,type,id,target]=head.split(' ');
    visibility.add(id+'.visible');
    if (type==='drop') visibility.add(target+'.visible');
    for (const part of normalized.split('->')[1].split(';')) {
      const [op,a,b]=part.trim().split(' ');
      if (op==='swap') swaps.push([a,b]);
    }
    if (!guards) continue;
    for (const guard of guards.split(' and ')) {
      const parts=/^([a-z][a-z0-9_]*(?:\.(?:x|y|visible))?) *(?:=|==|!=|<=|>=|<|>) *[0-9]{1,3}$/.exec(guard);
      assert.ok(parts,'Unexpected guard grammar');
      observed.add(parts[1]);
    }
  }
  const fields=[...observed].sort(), coords=fields.some(f=>/\.[xy]$/.test(f));
  const globals=fields.filter(f=>!f.includes('.'));
  const key=s=>JSON.stringify([
    ...globals.map(f=>requireValue(f==='score'?s.score:s.memory[f],'Unknown memory field')),
    ...s.actors.map(a=>coords?[a.visible,a.x,a.y]:a.visible)
  ]);
  // Also project the precise dependency closure. Hidden scenery and
  // movable pointers do not affect outcomes unless a guard, event or swap
  // can inspect their state. Prove equivalence on all graph edges below.
  const dependencies=new Set([...visibility,...fields]);
  let count;
  do {
    count=dependencies.size;
    for (const [a,b] of swaps) for (const axis of ['.x','.y']) {
      if (dependencies.has(a+axis) || dependencies.has(b+axis)) {
        dependencies.add(a+axis);dependencies.add(b+axis);
      }
    }
  } while (dependencies.size!==count);
  const logicalFields=[...dependencies].sort();
  const logicKey=s=>JSON.stringify(logicalFields.map(field=>{
    const [id,prop]=field.split('.');
    if (!prop) return requireValue(id==='score'?s.score:s.memory[id],'Unrecognized field');
    return requireValue(s.actors.find(a=>a.id===id)[prop],'Unrecognized property');
  }));
  return {fields,coords,key,declared,logicalFields,logicKey};
}

function quotient(nodes,deps) {
  const groups=new Map(),rows=[],partition=[];
  for (const n of nodes) {
    const key=deps.logicKey(n.state);
    if (!groups.has(key)) groups.set(key,groups.size);
    partition.push(groups.get(key));
  }
  nodes.forEach((n,i)=>{
    const g=partition[i];
    const row={
      distance:n.remaining,
      edges:n.edges.map(e=>[label(e.event),e.to<0?-1:partition[e.to]])
    };
    if (rows[g]) assert.deepEqual(row,rows[g],'Incorrect logic projection');
    else rows[g]=row;
  });
  const events=rows.flatMap(row=>row.edges);
  return {
    fields:deps.logicalFields,states:rows.length,transitions:events.length,
    winningTransitions:events.filter(([,to])=>to===-1).length,
    canWin:rows.filter(n=>n.distance!==null).length,
    deadEnds:rows.filter(n=>n.distance===null && !n.edges.length).length,
    softLocks:rows.filter(n=>n.distance===null && n.edges.length).length,
    graphSHA256:hash(rows)
  };
}

function round(script,page,observe) {
  const deps=projection(script);
  const nodes=[],indices=new Map(),terminal=new Set(),controls=new Set();
  const initial=requireValue(vm.start(script,false),'Invalid game');
  let transitions=0,winningTransitions=0,problems=[];
  function enqueue(state,prev,action) {
    const key=deps.key(state);
    if (indices.has(key)) return indices.get(key);
    if (nodes.length>=limits.nonterminalStatesPerRound) throw new Error('State cap reached, round unverified');
    const index=nodes.length;
    nodes.push({state,prev,action,from:[],edges:[],remaining:null,hint:null});
    indices.set(key,index);
    return index;
  }
  function pathTo(i) {
    const events=[];
    for (;i>0;i=nodes[i].prev) events.push(nodes[i].action);
    return events.reverse();
  }
  enqueue(initial,-1,null);
  for (let i=0;i<nodes.length;i++) {
    const node=nodes[i];
    const {events}=requireValue(vm.events(script,node.state),'VM cannot read reachable state');
    if (observe) observe(node.state,events,i);
    const choices=new Set();
    for (const e of events) {
      assert.ok(!choices.has(label(e)),'Duplicate event');
      choices.add(label(e));
      controls.add(label(e));
      if (++transitions>limits.transitionsPerRound || ++totalTransitions>limits.transitionsPerRun)
        throw new Error('Transition cap reached, round unverified');
      const next=requireValue(vm.act(script,node.state,e),'Enabled event rejected');
      let to=-1;
      if (next.won) {
        winningTransitions++;
        terminal.add(deps.key(next));
        assert.equal(vm.events(script,next)?.events.length,0,'Won state still accepts inputs');
        assert.equal(vm.hint(script,next),null,'Won state offers a hint');
      } else {
        to=enqueue(next,i,e);
        nodes[to].from.push(i);
      }
      node.edges.push({event:e,to});
    }
    node.hint=vm.hint(script,node.state);
  }

  // Reverse BFS from every edge entering victory, independent of hints.
  const queue=[];
  nodes.forEach((n,i)=>{
    if (n.edges.some(e=>e.to===-1)) {
      n.remaining=1;
      queue.push(i);
    }
  });
  for (let q=0;q<queue.length;q++) {
    const n=nodes[queue[q]];
    for (const from of n.from) {
      if (nodes[from].remaining!==null) continue;
      nodes[from].remaining=n.remaining+1;
      queue.push(from);
    }
  }
  const dist=i=>i===-1?0:nodes[i].remaining;
  const best=n=>n.edges.find(e=>dist(e.to)===n.remaining-1);
  let deadEnds=0,softLocks=0,hintsVerified=0,hintIssues=0,worstDistance=0;
  const histogram={};
  function issue(kind,i) {
    if (problems.length<5) problems.push({kind,state:i,replay:pathTo(i)});
  }
  nodes.forEach((n,i)=>{
    if (n.remaining===null) {
      if (n.edges.length) {softLocks++;issue('soft-lock',i);}
      else {deadEnds++;issue('dead-end',i);}
      return;
    }
    histogram[n.remaining]=(histogram[n.remaining]||0)+1;
    worstDistance=Math.max(worstDistance,n.remaining);
    // This proves that following hints from any verified node strictly
    // decreases the number of moves remaining until victory.
    const suggested=n.hint && n.edges.find(e=>label(e.event)===label(n.hint));
    if (suggested && dist(suggested.to)===n.remaining-1) hintsVerified++;
    else {hintIssues++;issue('missing-or-suboptimal-hint',i);}
  });
  assert.equal(queue.length+deadEnds+softLocks,nodes.length);
  const winningMoves=[];
  if (dist(0)!==null) {
    for (let i=0;i!==-1;) {
      const edge=best(nodes[i]);
      winningMoves.push(edge.event);
      i=edge.to;
    }
    const replay=winningMoves.reduce((s,e)=>vm.act(script,s,e),vm.start(script,false));
    assert.ok(replay?.won,'Shortest path replay failed');
    assert.equal(winningMoves.length,dist(0));
  }
  const logic=quotient(nodes,deps);
  const graph=nodes.map(n=>({
    key:deps.key(n.state),logicKey:deps.logicKey(n.state),distance:n.remaining,hint:n.hint?label(n.hint):null,
    edges:n.edges.map(e=>[label(e.event),e.to])
  }));
  return {
    result:{
      page,scriptSHA256:hash(script),graphSHA256:hash(graph),complete:true,
      guarded:deps.fields,allCoordinates:deps.coords,visibleFlags:true,logic,
      states:nodes.length,transitions,winningTransitions,terminalClasses:terminal.size,
      canWin:queue.length,deadEnds,softLocks,shortestWin:dist(0),worstDistance,histogram,
      hintsVerified,hintIssues,winningMoves,problems,
      controls:controls.size,unusedEvents:[...deps.declared].filter(e=>!controls.has(e))
    }, graph
  };
}

function project(name,brief,manuscript,proof) {
  const built=requireValue(writer.compile(brief,manuscript,catalog,uuid),'Original did not compile');
  const book=built.kind==='book';
  const steps=built.steps.concat(built.fork?.alternate||[]);
  const result={name,kind:built.kind,manuscriptSHA256:hash(manuscript),levels:[],complete:true};
  if (name==='Revision') {
    assert.ok(brief.previous?.pages);
    result.unchanged=manuscript.pages.map((p,i)=>p.text===brief.previous.pages[i]?.text && p.script===brief.previous.pages[i]?.script);
    assert.deepEqual(result.unchanged,[true,true,true,false],'Revision did not isolate the last turn');
  }
  if (book) {
    const main=built.steps.map((_,i)=>i+1);
    const alt=main.slice(0,2).concat(built.fork.alternate.map((_,i)=>built.steps.length+i+1));
    assert.equal(main.length,alt.length);
    assert.notEqual(steps[main.at(-1)-1].text,steps[alt.at(-1)-1].text);
    result.paths=[main,alt];
  } else proof[name]=[];
  steps.forEach((s,i)=>{
    const page=i+1;
    try {
      assert.ok(s.text.toLowerCase().split(/[^a-z]+/).includes(s.word),'Practice word missing');
      if (book) {
        const state=requireValue(vm.start(s.script,true),'Invalid book illustration');
        const visible=state.actors.filter(a=>a.visible);
        assert.ok(visible.length,'No visible illustration');
        result.levels.push({page,complete:true,scriptSHA256:hash(s.script),visibleActors:visible.length,
          layers:visible.reduce((sum,a)=>sum+(a.art?.length||0),0)});
      } else {
        const check=round(s.script,page);
        result.levels.push(check.result);
        proof[name].push(check.graph);
        const l=check.result;
        console.log(name,page,l.states+' nodes',l.transitions+' inputs',l.winningTransitions+' wins',
          l.canWin+' recoverable',l.hintsVerified+' optimal hints',l.shortestWin+' moves');
      }
    } catch (err) {
      result.complete=false;
      result.levels.push({page,complete:false,error:err.message});
      console.error(name,page,err.message);
    }
  });
  return result;
}

function totals(projects) {
  const games=projects.filter(p=>p.kind==='game');
  const books=projects.filter(p=>p.kind==='book');
  const rounds=games.flatMap(p=>p.levels).filter(l=>l.complete);
  const summary={projects:projects.length,games:games.length,books:books.length,rounds:rounds.length,
    bookPages:books.flatMap(p=>p.levels).filter(l=>l.complete).length,
    bookPaths:books.reduce((n,p)=>n+(p.paths?.length||0),0),
    complete:projects.every(p=>p.complete)};
  for (const key of ['states','transitions','winningTransitions','terminalClasses','canWin','deadEnds','softLocks','hintsVerified','hintIssues','shortestWin']) {
    summary[key]=rounds.reduce((sum,l)=>sum+l[key],0);
  }
  summary.allWinnable=summary.complete && summary.states===summary.canWin;
  summary.allHintsOptimal=summary.complete && summary.states===summary.hintsVerified;
  summary.logic={};
  for (const key of ['states','transitions','winningTransitions','canWin','deadEnds','softLocks']) {
    summary.logic[key]=rounds.reduce((sum,l)=>sum+l.logic[key],0);
  }
  return summary;
}

function main() {
  const projects=[],proof={};
  const revisionReady=fs.existsSync(revision);
  assert(revisionReady,'Missing the whale revision');
  for (const name of names.concat(revisionReady?['Revision']:[])) {
    try {
      let brief,manuscript;
      if (name==='Revision') {
        ({brief,manuscript}=read(revision));
        brief.pageIndex=3;
        brief.previous=read(path.join(examples,'CloudPost.json')).manuscript;
        assert.deepEqual(manuscript.pages.slice(0,3),brief.previous.pages.slice(0,3));
        assert.notDeepEqual(manuscript.pages[3],brief.previous.pages[3]);
      } else ({brief,manuscript}=read(path.join(examples,name+'.json')));
      projects.push(project(name,brief,manuscript,proof));
    } catch (err) {
      projects.push({name,complete:false,levels:[],error:err.message});
      console.error(name,err.message);
    }
  }
  const summary=totals(projects);
  const originals=totals(projects.filter(p=>p.name!=='Revision'));
  const result={
    vmSHA256:hash(fs.readFileSync(path.join(web,'studio-script.js'),'utf8')),
    compilerSHA256:hash(fs.readFileSync(path.join(web,'studio-original.js'),'utf8')),
    method:'Enabled events from the player VM, every reachable nonterminal logic state and transition, reverse reachability from all wins, replay from the initial state and optimal hint checks at every winning state. Graph destinations of -1 mark wins. Cosmetics ignored. Book pages compiled on both paths.',
    counting:'Top-level counts use the VM state key, retaining every coordinate if any coordinate is tested. Nested logic counts use the closure of fields read by guards and input availability through all possible swaps. Equivalent state groups have the same events, projected successor states and distance to victory.',
    limits,revisionReady,originals,summary,projects
  };
  write('graphs.json',proof,0);
  write('results.json',result);
  console.log('Seven originals',originals);
  if (revisionReady) console.log('With revision',summary);
  if (projects.some(p=>!p.complete) || !summary.allWinnable || !summary.allHintsOptimal) process.exitCode=1;
}
if (require.main===module) main();
module.exports={round,projection,project,totals};
