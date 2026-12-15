// Run from check-studio-contract.sh. Exercise the production TypeScript
// validator and author, with in-process stand-ins for KV and the provider.
const fs = require("node:fs"), assert = require("node:assert/strict"), path = require("node:path");
const root = path.resolve(process.argv[2]);
const project = require("node:module").createRequire(path.join(root,"package.json"));
const ts = project("typescript");
const catalog = project("./public/studio-catalog.json"), composer = project("./public/studio-brief.js");
const model = {exports:{}};
const source = fs.readFileSync(path.join(root,"lib/studio.ts"),"utf8");
const js = ts.transpileModule(source,{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,esModuleInterop:true}}).outputText;
let reply;
class Author {
    messages = {create: async ({system}) => ({stop_reason:"end_turn",content:[{type:"text",text:system.startsWith("You review") ? "SAFE" : JSON.stringify(reply)}]})};
}
const fixture = id => id === "@anthropic-ai/sdk" ? Author
    : id === "@/lib/slpAuth" ? {kvConfigured:()=>true,kvCmd:async()=>1}
    : id === "@/lib/rateLimit" ? {RL_SPEND_SCRIPT:"test-only"}
    : id.endsWith("/studio-catalog.json") ? catalog : id === "@/public/studio-brief.js" ? composer
    : id === "crypto" || id === "node:crypto" ? require(id)
    : assert.fail("Unexpected server dependency: "+id);
new Function("require","module","exports",js)(fixture,model,model.exports);
const {readActivity,readBrief,generateStudio} = model.exports;
async function run(){
    if(process.argv[4]==="return"){
        const docs=JSON.parse(fs.readFileSync(process.argv[3],"utf8"));
        docs.forEach((doc,index)=>assert.ok(readActivity(doc),"Server refused phone activity "+index));
        console.log("PASS "+docs.length+" native responses validated by server.");
        return;
    }
    const rows=[];
    const initial={kind:"game",play:"world",interests:["dinosaurs","space"],sound:"R",tone:"adventure",length:6,revision:0};
    const world=composer.parse("A blue rocket adventure with a fox and dinosaurs. Collect three shells in the wind.",null,catalog,initial);
    const book=composer.parse("An adventure story with a dinosaur and a rocket",null,catalog,initial);
    const engines=Object.keys(composer.engineNames);
    assert.equal(engines.length,22);
    process.env.SLP_AUTH_SECRET="local-only";
    process.env.SONA_STUDIO_MODEL="mock";
    process.env.SONA_STUDIO_HOURLY="12"; process.env.SONA_STUDIO_DAILY="250";
    const add = async (candidate, author)=>{
        const brief=readBrief(candidate);
        assert.ok(brief, JSON.stringify(candidate));
        if(author){
            const page=(entry,i)=>({word:entry.word,world:"sky",text:"Look at the "+entry.word+".",tag:brief.interests[i%brief.interests.length],
                scene:{motif:"rocket",layout:i%4,pose:"peek",weather:"stars"}});
            const steps=catalog.words[brief.sound].slice(0,brief.length).map(page);
            reply={title:"Ruby Finds a Star",steps};
            if(brief.kind==="book")reply.fork={left:"Walk home",right:"Fly home",alternate:steps.slice(2).map(p=>({...p,text:"The "+p.word+" came home."}))};
            else reply.levels=steps.map((_,i)=>({engine:brief.engines[i]||"band",goal:3,variant:i%3,obstacle:"wind",reward:"seed"}));
            process.env.ANTHROPIC_API_KEY="synthetic";
        }else delete process.env.ANTHROPIC_API_KEY;
        const entry=await generateStudio(brief,"synthetic");
        assert.equal(entry.source,author?"ai":"guided",JSON.stringify(candidate));
        rows.push({brief,...entry});
    };
    for(const sound of Object.keys(catalog.words)){
        for(const length of [4,6]){
            for(const [i,engine] of engines.entries()){
                const level={...world,sound,length,revision:i,engines:[engine,engines[(i+3)%engines.length]],rules:{goal:2+i%4,reward:"shell",obstacle:"fog"}};
                await add(level,false);
                if(length===4)await add(level,true);
            }
            for(const revision of [0,2])await add({...book,sound,length,revision},false);
            await add({...book,sound,length},true);
        }
    }
    fs.writeFileSync(process.argv[3],JSON.stringify(rows));
}
run().catch(error=>{console.error(error);process.exitCode=1});
