// Dedicated worker process. Keep the queue consumer out of request handlers
// and never enable it by importing this file into the web application.
import {createRequire} from "node:module";
import {pathToFileURL} from "node:url";
import {setTimeout as sleep} from "node:timers/promises";
import {connect} from "../scripts/studio-author.mjs";

const local=createRequire(import.meta.url);
const usage="node lib/studioJobsWorker.ts --check | --serve";
async function run(args:string[]) {
  if (args.length!==1 || !["--check","--serve"].includes(args[0])) {
    console.error(usage);
    process.exitCode=1;
    return;
  }
  if (process.env.VERCEL) throw Error("Use a separate worker");
  // Reuse the staging operator's TypeScript loader. It resolves only the
  // repo's own checked-in modules. Drafts never enter the module loader.
  const link=connect();
  try {
    const jobs=local("./studioJobs.ts") as typeof import("./studioJobs");
    const ready=jobs.jobsReady() && process.env.SONA_STUDIO_JOBS_WORKER==="1";
    if (args[0]==="--check") {
      console.log(ready?"Worker configuration present. No service contacted.":"Worker disabled or configuration incomplete.");
      if (!ready) process.exitCode=2;
      return;
    }
    if (!ready) throw Error("Not configured");
    const shutdown=new AbortController();
    const stop=()=>shutdown.abort();
    process.once("SIGINT",stop);
    process.once("SIGTERM",stop);
    console.log("Studio worker started.");
    let failures=0;
    while (!shutdown.signal.aborted) {
      let pause=2500;
      try {
        // SIGTERM lets a claimed request settle before exiting. There is
        // no catch-and-retry around a model request or settlement.
        if (await jobs.runStudioJob()) pause=0;
        failures=0;
      } catch {
        failures=Math.min(5,failures+1);
        pause=Math.min(30000,1000*2**failures);
        console.error("Studio worker check failed. Inspect the private ledger if a build was in progress.");
      }
      if (pause) await sleep(pause,undefined,{signal:shutdown.signal}).catch(()=>{});
    }
  } finally {
    link.release();
  }
}
if (process.argv[1] && pathToFileURL(process.argv[1]).href===import.meta.url) {
  run(process.argv.slice(2)).catch(()=>{
    console.error("Unable to start Studio worker. Check Node 24, dependencies and worker configuration.");
    process.exitCode=1;
  });
}
