// Offline export. Only validated aggregate values reach this template.
// Import the logo and fonts at export time so the file travels by itself.
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";

const asset = name => readFileSync(new URL("../public/" + name,import.meta.url)).toString("base64");
const count = n => n.toLocaleString("en-US");
const date = day => new Date(day+"T00:00Z").toLocaleDateString("en-US",{
  month:"short",day:"numeric",year:"numeric",timeZone:"UTC"
});

// Serialized into the offline document, with an exact script hash in its CSP.
function calculator(known,approved) {
  const el = id => document.getElementById(id);
  const all = Array.from(document.querySelectorAll("input"));
  const write = (id,text) => { el(id).textContent = text; };
  const number = n => n.toLocaleString("en-US");
  const dollars = (n,digits=2) => n.toLocaleString("en-US",{
    style:"currency",currency:"USD",minimumFractionDigits:digits,maximumFractionDigits:digits
  });
  const cost = n => n > 0 && n < 0.005 ? "< $0.01" : dollars(n);
  function update() {
    let first;
    const inputs = {};
    for (const field of all) {
      const value = field.valueAsNumber;
      const invalid = !field.validity.valid || !Number.isFinite(value);
      field.setAttribute("aria-invalid",String(invalid));
      if (invalid && !first) first = field;
      inputs[field.id] = value;
    }
    if (first) {
      const rule = first.step === "1" ? "a whole number" : first.step === "0.01" ?
        "a price with up to two decimal places" : "a rate with up to six decimal places";
      write("warning",first.dataset.label + " needs " + rule + " from " + first.min + " to " + number(Number(first.max)) + ".");
      document.querySelectorAll("output").forEach(item=>{item.textContent="—";});
      write("share","Correct the highlighted field to see the estimate.");
      el("split").style.width="0%";
      el("breakdown").hidden=true;
      return;
    }
    write("warning","");
    el("breakdown").hidden=false;
    const {parents,builds,revisions,price,plays,inTokens,outTokens,inRate,outRate} = inputs;
    const creations = parents*(builds+revisions);
    const input = inTokens*inRate/1000000;
    const output = outTokens*outRate/1000000;
    const unit = input+output;
    const spend = creations*unit;
    const gross = parents*price;
    write("monthlyCost",cost(spend));
    write("mobileCost",cost(spend));
    const forecast = el("monthlyCost").parentElement;
    forecast.classList.toggle("long",cost(spend).length>7);
    forecast.style.setProperty("--digits",cost(spend).length);
    write("gross",dollars(gross));
    write("volume",number(creations));
    write("unit",unit<0.0000005 ? "< $0.000001" : unit.toLocaleString("en-US",{
      style:"currency",currency:"USD",minimumFractionDigits:3,maximumFractionDigits:6
    }));
    write("perParent",cost(unit*(builds+revisions)));
    write("inputCost",cost(input*creations));
    write("outputCost",cost(output*creations));
    write("replays",number(plays));
    el("split").style.width=(100*input/unit)+"%";
    const portion = gross ? spend/gross : 0;
    write("share",gross===0 ? "Set a parent count to see the share of sales." :
      portion > 1+1e-12 ? "Estimated AI spend exceeds gross sales by " + cost(spend-gross) + "." :
      "AI uses " + (portion*100).toLocaleString("en-US",{maximumFractionDigits:2}) + "% of gross sales.");
    el("share").classList.toggle("over",portion>1+1e-12);
    write("compared",number(creations));
    if (!approved) write("rateProjection","Unavailable");
    else {
      // Use the full seven-day ratio, including unsuccessful builds. Round
      // once at the end. This calculation ignores the editable token rates.
      const numerator = known*BigInt(creations);
      const cents = (numerator*2n+approved*10000n)/(2n*approved*10000n);
      write("rateProjection",cents===0n && numerator ? "< $0.01" :
        "$"+number(cents/100n)+"."+String(cents%100n).padStart(2,"0"));
    }
  }
  all.forEach(field=>field.addEventListener("input",update));
  el("reset").addEventListener("click",()=>{
    all.forEach(field=>{field.value=field.defaultValue;});
    update();
  });
  update();
}

function field(id,label,value,max=10000,{min=0,step="1",money=false}={}) {
  return `<label for="${id}"><span>${label}</span><span class="control${money?" money":""}">
  <input type="number" id="${id}" data-label="${label}" inputmode="${step==="1"?"numeric":"decimal"}"
    autocomplete="off" required min="${min}" max="${max}" step="${step}" value="${value}" aria-describedby="warning"></span></label>`;
}
const meter = {min:0.000001,step:"0.000001",money:true};

export function costPage({demo,monthly,days,rows,total,remaining,free,daily,hold,estimate,usd}) {
  const [,done,,,input,output,known,allocated] = total;
  const value = n => usd(n).replace(/(\.\d\d)0+$/,"$1").replace(/(\.\d\d\d*[1-9])0+$/,"$1");
  const perApproval = done ? value((known+done/2n)/done) : "Unavailable";
  const source = demo ? "Synthetic" : "Recorded";
  const js = `(${calculator.toString()})(${known}n,${done}n);`;
  const signature = createHash("sha256").update(js).digest("base64");
  const max = rows.reduce((n,row)=>row && row[7]>n ? row[7] : n,1n);
  const barWidth = amount => Number(amount*1000n/max)/10;
  function ledgerRow(day,row,aggregate=false) {
    if (!row) return `<tr class="empty"><th scope="row">${day}</th><td colspan="7">No ledger</td></tr>`;
    const [started,approved,calls,unknown,,,estimate,assigned] = row;
    const labels = ["Builds","Approved","Calls","Uncertain","Known","Held"];
    const columns = [count(started),count(approved),count(calls),count(unknown),value(estimate),value(assigned-estimate)];
    return `<tr><th scope="row">${day}</th>${columns.map((v,i)=>`<td data-title="${labels[i]}">${v}</td>`).join("")}
      <td class="route" aria-hidden="true">${aggregate?"":`<div class="bar"><i style="width:${barWidth(estimate)}%"></i><b style="width:${barWidth(assigned-estimate)}%"></b></div>`}</td></tr>`;
  }
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; connect-src 'none'; form-action 'none'; base-uri 'none'; img-src data:; font-src data:; style-src 'unsafe-inline'; script-src 'sha256-${signature}'">
<title>${demo?"Synthetic demo · ":""}Creator costs · Sona Originals</title>
<style>
@font-face{font-family:Nunito;src:url(data:font/woff2;base64,${asset("fonts/nunito.woff2")});font-weight:300 1000}
@font-face{font-family:Baloo;src:url(data:font/woff2;base64,${asset("fonts/baloo2.woff2")});font-weight:400 900}
${readFileSync(new URL("./studio-cost-page.css",import.meta.url),"utf8")}
</style>
</head>
<body>
<header><div class="wrap line">
  <div class="brand"><img alt="" width="40" height="40" src="data:image/png;base64,${asset("icon-192.png")}">
  <span>Sona <em>Originals</em></span></div>
  <strong class="badge ${demo?"demo":""}">${demo?"SYNTHETIC DEMO":"PRIVATE SNAPSHOT"}</strong>
</div></header>
<main class="wrap">
  <div class="intro">
    <h1>What will creation cost?</h1>
    <p>Plan a month of games and books. ${demo?"All ledger figures below are invented examples.":"The saved ledger stays fixed as you explore."}</p>
  </div>
  <noscript><style>.workspace,.compare{display:none}</style><section class="card"><h2>Illustrative monthly AI cost</h2>
    <p>100 paying parents × 10 generations at $0.069 each comes to $69.00. Enable JavaScript locally to change these assumptions.</p></section></noscript>
  <div class="workspace">
    <section class="card controls" aria-labelledby="plan">
      <div class="line tools"><div><h2 id="plan">Monthly assumptions</h2><div class="mobile">Monthly AI cost · <output id="mobileCost"></output></div></div><button id="reset" type="button">Reset</button></div>
      <div class="grid">
        ${field("parents","Paying parents",100,1000000)}
        ${field("price","Price per parent",20,10000,{money:true,min:0.01,step:"0.01"})}
        ${field("builds","New builds per parent",8)}
        ${field("revisions","Revisions per parent",2)}
      </div>
      <p class="note">The proposed $20 parent plan is an assumption. Each revision counts as another generation.</p>
      <hr>
      <h3>AI usage per generation</h3>
      <p class="note">Include all calls for writing, review and any retries.</p>
      <div class="grid">
        ${field("inTokens","Input tokens",12000,1000000,{min:1})}
        ${field("outTokens","Output tokens",4500,1000000,{min:1})}
        ${field("inRate","USD per 1M input tokens",2,1000,meter)}
        ${field("outRate","USD per 1M output tokens",10,1000,meter)}
      </div>
      <p class="note">Illustrative Sonnet 5.5 rates. Enter the prices on your provider account.</p>
      <p id="warning" role="alert"></p>
    </section>
    <div class="results">
      <section class="forecast" aria-labelledby="forecast">
        <svg class="stars" aria-hidden="true" viewBox="0 0 90 86"><path fill="#ffdf8b" d="M50 4Q54 35 80 39Q54 44 50 72Q45 43 19 39Q45 34 50 4"/><path fill="#90e3d9" d="M16 50Q18 64 32 66Q18 68 16 82Q14 68 0 66Q14 64 16 50M15 3Q17 12 25 13Q17 14 15 23Q13 14 5 13Q13 12 15 3"/></svg>
        <h2 id="forecast">Projected monthly AI cost</h2>
        <output id="monthlyCost" aria-live="polite">—</output>
        <p><output id="volume"></output> generations at <output id="unit"></output> each</p>
        <div id="breakdown">
          <div class="split"><span id="split"></span></div>
          <div class="line keys"><span>Input <output id="inputCost"></output></span><span>Output <output id="outputCost"></output></span></div>
        </div>
        <dl>
          <div><dt>AI cost per parent</dt><dd><output id="perParent"></output></dd></div>
          <div><dt>Gross monthly sales</dt><dd><output id="gross"></output></dd></div>
        </dl>
        <p id="share"></p>
        <p class="fine">USD before Apple fees, taxes, refunds, hosting and other operating expenses. This is a planning estimate.</p>
      </section>
      <section class="plays">
        <div><h3>Play it again for free</h3><p><output id="replays"></output> plays of saved activities add <b>$0</b> in AI costs. Family playback uses no model calls.</p></div>
        ${field("plays","Total plays",10000,1000000000)}
      </section>
    </div>
  </div>
  <section class="card ledger" aria-labelledby="history">
    <div class="line top"><div><div class="eyebrow">${demo?"SYNTHETIC DATA · EXAMPLE ONLY":"RECORDED USAGE · OWNER ONLY"}</div><h2 id="history">Seven-day ledger</h2></div>
    <div class="stamp">${date(days[0])} – ${date(days.at(-1))} UTC</div></div>
    <p class="detail">${demo?"These figures are fictional and independent of the calculator.":"This snapshot uses recorded token estimates and the original configured rates."} The cost per approval includes rejected attempts and repairs.</p>
    <div class="totals">
      <div><span>Known cost</span><strong>${value(known)}</strong></div>
      <div><span>Held in reserve</span><strong>${value(allocated-known)}</strong></div>
      <div><span>Per approved build</span><strong>${perApproval}</strong></div>
      <div><span>Daily headroom</span><strong>${value(free)}</strong></div>
    </div>
    <div class="compare">
      <span>At the ${source.toLowerCase()} rate, <output id="compared"></output> approved builds would cost</span>
      <output id="rateProjection"></output>
    </div>
    ${monthly?`<p class="detail">Saved scenario for ${count(monthly)} approvals at this rate · ${estimate(monthly)}</p>`:""}
    <table>
      <caption>${source} daily totals in UTC. Known and held amounts in USD.</caption>
      <thead><tr><th>UTC date</th><th>Builds</th><th>Approved</th><th>Calls</th><th>Uncertain</th><th>Known</th><th>Held</th><th class="route" aria-label="Relative allocation"></th></tr></thead>
      <tbody>${days.map((day,i)=>ledgerRow(day,rows[i])).join("")}</tbody>
      <tfoot>${ledgerRow("7 days",total,true)}</tfoot>
    </table>
    <div class="explain">
      <p><b class="known">Known</b> includes estimated costs from ${count(input)} input and ${count(output)} output tokens. Calls appear after a build settles.</p>
      <p><b class="held">Held</b> covers pending or uncertain costs. Uncertain counts settled builds with missing usage. Held amounts are excluded from estimates.</p>
      <p><b>Daily headroom</b> uses the ${date(days.at(-1))} allocation and a ${value(daily)} cap. ${remaining<0n?`Allocation exceeds the cap by ${value(-remaining)}.`:`Room for ${count(free/hold)} full reservations of ${value(hold)} each.`}</p>
    </div>
  </section>
  <footer>Local calculator · Changes stay in this window. Reopen the file to restore the assumptions.</footer>
</main>
<script>${js}</script>
</body>
</html>`;
}
