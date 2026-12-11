// SHIP1: what reaches the phone. public/ has no build step and the iOS shell
// remote-loads the live site, so the Cache-Control header IS the update
// mechanism — and it was also the reason every hop of a session re-downloaded
// sona.js (82 KB gzipped): no-store throws the copy away. no-cache keeps it
// and asks "still current?", which Vercel answers with a 304 and a few bytes.
// Both are fresh on deploy; only one is fast between deploys.
import { readFileSync, readdirSync, existsSync } from "fs";
import { fileURLToPath } from "url";
import path from "path";
const APP = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
let fails = 0;
const ok = (n, p, extra) => { if (!p) fails++; console.log((p ? "PASS " : "FAIL ") + n + (p ? "" : "  → " + (extra || ""))); };

const cfg = readFileSync(APP + "/next.config.js", "utf8");
const strip = (t) => t.replace(/\/\*[\s\S]*?\*\//g, "").replace(/^\s*\/\/.*$/gm, "");
const code = strip(cfg);
ok("the app shell revalidates instead of re-downloading",
  /"no-cache, max-age=0, must-revalidate"/.test(code) && !/"no-store/.test(code),
  "no-store re-fetches 82 KB on every page of a child's session");
ok("…and still forces a check on every load, so a deploy is visible on the next one",
  /must-revalidate/.test(code) && /max-age=0/.test(code));
ok("the page list is read from disk, not hand-written", /readdirSync\(join\(__dirname, "public"\)\)/.test(code),
  "a hand-written list went stale the last time and left the home screen cacheable");
ok("sona.js itself is covered", /source: "\/sona\.js"/.test(code));
// The buddy helpers, the four play engines and the Trophy Road's sheet carry
// methods pages call (a buddy to draw, a level to play): a stale edge copy
// beside a fresh page is the case the header exists to prevent.
for (const f of ["crafted-buddies.js", "hoops.js", "soccer.js", "dino.js", "bubbles.js", "crafted-road.css"])
  ok("/" + f + " is covered too", new RegExp('source: "/' + f.replace(/\./g, "\\.") + '", headers: noStore').test(code),
    "a page calls its new methods; an old cached copy would be missing them");
// every page in public/ exists to be covered — the glob above is what covers them
const pages = readdirSync(APP + "/public").filter((f) => f.endsWith(".html"));
ok("there are pages for the glob to cover", pages.length > 20, String(pages.length));

// ── the daily story (STORY1, 22 Oct 2026): what its pages call, and what they show ──
// The player calls SayIt.line and reads window.SonaAdventures; each story game
// hands the engine its play script by name. A stale edge copy of any of them
// beside a fresh page is the case the header exists to prevent; a stale voice
// manifest would send a re-worded line to the live voice for good.
{
  for (const f of ["lighthouse.js", "windup.js", "bridge.js", "lighthouse.css", "windup.css", "bridge.css", "adventures.js", "crafted-adventure.css", "arcade-sayit.js", "assets/adventure/voice/manifest.js"])
    ok("/" + f + " revalidates on every load (the daily story)", new RegExp('source: "/' + f.replace(/[./]/g, "\\$&") + '", headers: noStore').test(code),
      "a story page calls into it by name; an old cached copy would be missing what it calls");
  ok("/daily-adventures/* (Days 4-14's games, their words and the shell) revalidates on every load", /source: "\/daily-adventures\/:path\*", headers: noStore/.test(code),
    "story-game.html puts a day's game in by name; an old cached copy beside a fresh page never starts");

  // Every picture the story shows is on disk: a scene names its picture,
  // /assets/adventure/<story>/<art>.webp; Home and the player's start card
  // show /assets/crafted/home-<hero>.webp; the Arcade door home-arcade.webp.
  // A missing picture is the story's wash with the caption on it, never a
  // blank page, but it is a missing page of the story all the same.
  const vm = await import("node:vm");
  const box = { window: {} };
  vm.runInNewContext(readFileSync(APP + "/public/adventures.js", "utf8"), box);
  const A = box.window.SonaAdventures || {};
  const sonaSrc = readFileSync(APP + "/public/sona.js", "utf8");
  const daysSrc = (sonaSrc.match(/const STORY_DAYS = \[([\s\S]*?)\n  \];/) || ["", ""])[1];
  const days = [...daysSrc.matchAll(/\{ id: "([a-z]+)", game: "([a-z]+)",(?: controller: "([a-z]+)",)? page: "([^"]+)", hero: "([a-z]+)"/g)].map((m) => ({ id: m[1], game: m[2], controller: m[3] || null, page: m[4], hero: m[5] }));
  ok("sona.js's STORY_DAYS lists the stories, and adventures.js holds the scenes of exactly those", days.length >= 1 && days.map((d) => d.id).sort().join() === Object.keys(A).sort().join(),
    "STORY_DAYS: " + days.map((d) => d.id).join() + " / adventures.js: " + Object.keys(A).join());
  const lost = [];
  for (const [id, story] of Object.entries(A)) for (const sc of [...(story.intro || []), ...(story.ending || [])]) {
    const f = "public/assets/adventure/" + id + "/" + sc.art + ".webp";
    if (!/^[a-z0-9-]+$/.test(String(sc.art)) || !existsSync(APP + "/" + f)) lost.push(f);
  }
  const scenes = Object.values(A).reduce((n, s) => n + (s.intro || []).length + (s.ending || []).length, 0);
  ok("every picture adventures.js names is on disk (" + scenes + " scenes)", scenes > 0 && lost.length === 0, lost.join(", "));
  const homes = days.map((d) => "public/assets/crafted/home-" + d.hero + ".webp").concat(["public/assets/crafted/home-arcade.webp"]).filter((f) => !existsSync(APP + "/" + f));
  ok("…and so is each story's Home picture, and the Arcade door's", homes.length === 0, homes.join(", "));
  // Days 1-3: a page of their own; Days 4-14: the one shared page and their game's two files
  const noPage = days.filter((d) => d.controller
    ? d.page !== "/story-game.html?story=" + d.id || !existsSync(APP + "/public/story-game.html") || !existsSync(APP + "/public/daily-adventures/" + d.controller + ".js") || !existsSync(APP + "/public/daily-adventures/" + d.controller + ".css")
    : d.page !== "/arcade-" + d.game + ".html" || !existsSync(APP + "/public" + d.page)).map((d) => d.page);
  ok("…and each story's game page", days.length > 0 && noPage.length === 0, noPage.join(", "));

  // THE RECORDED VOICE (P8). /assets/adventure/voice/manifest.js may be
  // missing: then every line is the live voice. When it is there, every file
  // it lists is on disk, is named by the hash the player computes (FNV-1a,
  // 32-bit, of TTS_CACHE_VERSION + "|" + the line), and carries a line the
  // story still says; and no recording sits in the folder unlisted.
  const lines = new Set();
  for (const story of Object.values(A)) for (const sc of [...(story.intro || []), ...(story.ending || [])]) {
    if (typeof sc.line === "string") lines.add(sc.line); else if (sc.line) { lines.add(sc.line.big); if (sc.line.little) lines.add(sc.line.little); }
  }
  const ver = (sonaSrc.match(/const TTS_CACHE_VERSION = "([^"]+)"/) || [])[1];
  const fnv = (t) => { let h = 0x811c9dc5; for (const b of Buffer.from(ver + "|" + t, "utf8")) { h ^= b; h = Math.imul(h, 0x01000193) >>> 0; } return h.toString(16).padStart(8, "0"); };
  const player = readFileSync(APP + "/public/adventure.html", "utf8");
  ok("the player names a recorded line by that hash (TTS_CACHE_VERSION, FNV-1a)", !!ver && /h = 0x811c9dc5;/.test(player) && /\(\(S && S\.TTS_CACHE_VERSION\) \|\| "v9"\) \+ "\|" \+ text/.test(player) && /"\/assets\/adventure\/voice\/" \+ h \+ "\.mp3"/.test(player),
    "the player's voiceHash() moved: re-read this check");
  const VDIR = APP + "/public/assets/adventure/voice";
  if (!existsSync(VDIR + "/manifest.js")) {
    const strays = existsSync(VDIR) ? readdirSync(VDIR).filter((f) => f.endsWith(".mp3")) : [];
    ok("no recorded voice yet: every story line is the live voice, and no recording sits there unlisted", strays.length === 0, strays.join(", "));
  } else {
    const vbox = { window: {} };
    vm.runInNewContext(readFileSync(VDIR + "/manifest.js", "utf8"), vbox);
    const files = (vbox.window.SonaAdventureVoice || {}).files || {};
    const keys = Object.keys(files);
    const bad = keys.filter((h) => !/^[0-9a-f]{8}$/.test(h) || fnv(files[h]) !== h || !existsSync(VDIR + "/" + h + ".mp3"));
    ok("every recorded line in the manifest is on disk, under the hash of its own words", keys.length > 0 && bad.length === 0, bad.join(", "));
    const stale = keys.filter((h) => !lines.has(files[h]));
    ok("…and every one is a line the story still says (a re-worded line falls back to the live voice)", stale.length === 0, stale.map((h) => files[h]).join(" | "));
    const strays = readdirSync(VDIR).filter((f) => f.endsWith(".mp3") && !(f.slice(0, -4) in files));
    ok("…and no recording sits in the folder unlisted", strays.length === 0, strays.join(", "));
    const unrecorded = [...lines].filter((t) => !files[fnv(t)]);
    console.log("     (" + (lines.size - unrecorded.length) + " of " + lines.size + " story lines recorded" + (unrecorded.length ? "; the rest play in the live voice" : "") + ")");
  }
}


// ── the root, and what a shared link looks like ──
// The clinicians' front door at the root is the plans page, also served at
// /plans (20 Nov 2026). The family page has its own address.
{
  const parents = readFileSync(APP + "/public/parents.html", "utf8");
  const slps = readFileSync(APP + "/public/for-slps.html", "utf8");

  const rewrites = code.slice(code.indexOf("async rewrites()"), code.indexOf("async redirects()"));
  const redirects = code.slice(code.indexOf("async redirects()"));
  // GHLEXIT1 (24 Nov 2026, Travis: "an opt in page too separate from
  // payments page", at "straight up speaksona.com"): / is the opt-in, and
  // GoHighLevel's old /checkout links open the plans.
  const start = readFileSync(APP + "/public/start.html", "utf8");
  ok("the root serves the clinicians' opt-in, /plans and /checkout the plans page, and /for-parents the family page",
    /source:\s*"\/"\s*,\s*destination:\s*"\/start\.html"/.test(rewrites) &&
    /source:\s*"\/plans"\s*,\s*destination:\s*"\/for-slps\.html"/.test(rewrites) &&
    /source:\s*"\/checkout"\s*,\s*destination:\s*"\/for-slps\.html"/.test(rewrites) &&
    // BF1: the Black Friday opt-in, and the plans page in its mode.
    /source:\s*"\/blackfriday"\s*,\s*destination:\s*"\/bf\.html"/.test(rewrites) &&
    /source:\s*"\/blackfriday\/plans"\s*,\s*destination:\s*"\/for-slps\.html"/.test(rewrites) &&
    /source:\s*"\/for-parents"\s*,\s*destination:\s*"\/parents\.html"/.test(rewrites));
  // THE 308 TRAP (17 Nov 2026): /for-slps has been a permanent redirect to /
  // since 12 Nov, and a browser keeps one. Pointing anything back at
  // /for-slps (the plans, a rewrite, a link) would loop a returning visitor.
  ok("the old clinician URL still redirects permanently to the root, and nothing sends anyone back to it",
    /source:\s*"\/for-slps"\s*,\s*destination:\s*"\/"\s*,\s*permanent:\s*true/.test(redirects) &&
    !/destination:\s*"\/for-slps"/.test(code) && !/source:\s*"\/for-slps"/.test(rewrites) &&
    !/href="\/for-slps["?#]/.test(slps));
  ok("each landing page declares its canonical and shared URL",
    /rel="canonical" href="https:\/\/www\.speaksona\.com\/for-parents"/.test(parents) &&
    /og:url" content="https:\/\/www\.speaksona\.com\/for-parents"/.test(parents) &&
    /rel="canonical" href="https:\/\/www\.speaksona\.com\/plans"/.test(slps) &&
    /og:url" content="https:\/\/www\.speaksona\.com\/plans"/.test(slps) &&
    /rel="canonical" href="https:\/\/www\.speaksona\.com\/"/.test(start) &&
    /og:url" content="https:\/\/www\.speaksona\.com\/"/.test(start));
  ok("every landing route revalidates (a rewritten path is not on the list read from disk)",
    ["/", "/plans", "/checkout", "/blackfriday", "/blackfriday/plans", "/discount", "/for-parents"].every((r) => new RegExp('source: "' + r.replace(/\//g, "\\/") + '", headers: noStore').test(code)));

  // A LINK WITH NO CARD IS A GREY BOX. The pages are static and inherit
  // nothing from app/layout.tsx, so each carries its own.
  for (const [name, page, img] of [["the parent page", parents, "og-parents.png"], ["the clinician plans page", slps, "og-slp.png"], ["the clinicians' opt-in", start, "og-slp.png"]]) {
    for (const tag of ["og:title", "og:description", "og:image", "og:url", "twitter:card"]) {
      ok(`${name}: a shared link carries ${tag}`, new RegExp('(property|name)="' + tag + '"').test(page));
    }
    ok(`${name}: the card's image is an absolute URL, because a scraper resolves it against nothing`,
      // (?v=N: a new picture under the same name, so a scraper's cache of the old one is not reused)
      new RegExp('og:image" content="https://speaksona\\.com/' + img.replace(".", "\\.") + '(\\?v=\\d+)?"').test(page));
    // A CARD POINTING AT A 404 IS WORSE THAN NO CARD.
    const og = APP + "/public/" + img;
    ok(`${name}: …and that image is actually in the repo`, existsSync(og));
    if (existsSync(og)) {
      const b = readFileSync(og);
      const w = b.readUInt32BE(16), h = b.readUInt32BE(20);
      ok(`${name}: …at the dimensions the tags promise`, w === 1200 && h === 630, w + "x" + h);
      ok(`${name}: …declared, so the scraper does not have to fetch it to lay the card out`,
        /og:image:width" content="1200"/.test(page) && /og:image:height" content="630"/.test(page));
    }
    ok(`${name} declares an icon, so the tab is not blank`, /rel="icon"/.test(page) && /rel="apple-touch-icon"/.test(page));
    ok(`${name} never claims a certification Rachel does not hold`,
      !/\bCCC\b|board-certified|ASHA-certified|\bcertified\b|fully licensed/i.test(page));
  }

  // ONE PROMISE, EVERYWHERE IT IS READ: the parent ads' own headline, on the
  // page, the tab and the card, so the page says what the ad said.
  ok("the parent page's headline, tab title and shared card all say 'Speech practice kids love'",
    /<h1>Speech practice kids love\.<\/h1>/.test(parents) &&
    /<title>Speech practice kids love — Sona<\/title>/.test(parents) &&
    /og:title" content="Speech practice kids love\."/.test(parents) &&
    /twitter:title" content="Speech practice kids love\."/.test(parents));
  // 1 Oct 2026 (Travis): "Built with Rachel, MS, CF-SLP, a pediatric
  // speech-language pathologist in her clinical fellowship".
  ok("…and it names Rachel's credential in the settled words", /Built with Rachel, MS, CF-SLP, a pediatric speech-language pathologist in her clinical fellowship/.test(parents));
  // 29 Sep 2026: Travis asked for "MS, CF-SLP" wherever Rachel is presented as an SLP — her byline on the parent page carries it.
  ok("…and her byline carries her credentials: Rachel Wardrop, MS, CF-SLP", /Rachel Wardrop, MS, CF-SLP &middot; Co-founder/.test(parents));

  // A PARENT PAGE HAS NO SIGN IN. From 22 Oct 2026 it had no way to the
  // clinician side at all (Travis: "speaksona.com is only for parents"); from
  // 12 Nov 2026 (Travis: "sell to slps", findable) it has exactly one, a
  // small "For speech therapists" in the footer, and nothing above it.
  const pHeader = (parents.match(/<header[\s\S]*?<\/header>/) || [""])[0].replace(/<!--[\s\S]*?-->/g, "");
  const pShown = parents.replace(/<!--[\s\S]*?-->/g, "").replace(/<script[\s\S]*?<\/script>/g, "").replace(/<style[\s\S]*?<\/style>/g, "");
  ok("the parent page's header: the logo and one Start free, no Sign in",
    (pHeader.match(/<a\b/g) || []).length === 1 && /<button class="btn sm" id="topGo" type="button">Start free<\/button>/.test(pHeader) && !/Sign in|slp-login/.test(pHeader));
  const pAbove = pShown.slice(0, pShown.indexOf("<footer"));
  const pFooter = (pShown.match(/<footer[\s\S]*?<\/footer>/) || [""])[0];
  ok("…and its one link to the clinician side is the footer's 'For speech therapists' — nothing above the footer, no sign-in",
    !/href="\/(for-slps|slp-login|slp\b|slps\b)/.test(pAbove) && (pFooter.match(/href="\/"/g) || []).length === 1 &&
    /<a href="\/">For speech therapists<\/a>/.test(pFooter) && !/href="\/(slp-login|slp\b|slps\b)/.test(pShown));
  const pForm = (parents.match(/<form class="signup" id="signup"[\s\S]*?<\/form>/) || [""])[0];
  ok("the parent page's one form: an email, one button, no 'I'm a…' and no name",
    /id="fEmail" type="email"/.test(pForm) && (pForm.match(/<button\b/g) || []).length === 1 && (pForm.match(/<input\b/g) || []).length === 1 &&
    !/<select/.test(pForm) && !/name/i.test(pForm.replace(/aria-label|class="|autocomplete="email"/g, "")) &&
    (parents.match(/<form\b/g) || []).length === 1);
  ok("…it posts as a parent, and asks for nothing about a child",
    /JSON\.stringify\(Object\.assign\(\{ email: email, role: "parent", source: src, welcome: !APP_READY \}, attrib\)\)/.test(parents));
  ok("…and both other Start free buttons bring the visitor back to it",
    /\$\("topGo"\)\.onclick = toForm;/.test(parents) && /\$\("finalGo"\)\.onclick = toForm;/.test(parents) &&
    (pShown.match(/>Start free</g) || []).length === 3);
  ok("…with nothing under the form's button: no list line, no 'Next' hint, no 'No card' note",
    !/class="consent"|id="mNext"|class="hnote"/.test(pShown));
  ok("the parent page ends at the App Store, or at the web app on Android",
    /var APP_STORE = "https:\/\/apps\.apple\.com\/us\/app\/sona-speech\/id6785755867";/.test(parents) &&
    /var NEXT_URL = android \? "\/onboarding\.html" : APP_STORE;/.test(parents));

  // NO PRICE ON THE PARENT PAGE. The App Store sets the iPhone price and the
  // family price moves with the charter count; the page reads the switch from
  // /api/charter for its cost answer and never prints a figure.
  ok("the parent page never quotes a dollar figure", !/\$\s?\d/.test(pShown) && !/\$\s?\d/.test((parents.match(/<script>\s*\(function \(\) \{[\s\S]*<\/script>/) || [""])[0].replace(/\$\(/g, "")));
  ok("…and its cost answer reads the switch", /fetch\("\/api\/charter"\)/.test(parents) && /typeof j\.free !== "boolean"/.test(parents));

  // THE PICTURES SHOW THE APP AS IT IS. The ads' screens asked for STAR MODE
  // power-ups, removed on 24 Sep; those are painted out of the pictures, and
  // no word of them may come back in the copy.
  ok("the parent page never mentions the removed power-ups", !/golden keys|frenzy|star mode|power-?up/i.test(pShown));
  const srcs = [...new Set([...parents.matchAll(/(?:src|href)="(\/[^"#?]+\.(?:webp|png|jpg|svg|woff2|css))"/g)].map((m) => m[1]))];
  const missing = srcs.filter((u) => !existsSync(APP + "/public" + u));
  ok("every picture, font and stylesheet the parent page asks for is in the repo", srcs.length > 25 && missing.length === 0, missing.join(", "));

  // THE COUNTS ARE THE CATALOG'S. The game count is every game Home opens,
  // never one it shows as Coming soon (the Say & Play games are parked until
  // each is rebuilt, Travis, 26 Sep 2026), the books are the bookshelf's
  // (below), and "19 speech sounds" is ALL_SOUNDS. Bring a game back and
  // this fails until the page says so.
  const sona = readFileSync(APP + "/public/sona.js", "utf8");
  const acts = sona.slice(sona.indexOf("const GAME_ACTS = {"), sona.indexOf("\n  };", sona.indexOf("const GAME_ACTS = {")));
  const all = [...acts.matchAll(/^\s{4}(\w+):\s*\{ name: "([^"]+)"([^\n]*)/gm)];
  const games = all.filter((m) => !/comingSoon: true/.test(m[3])), parkedGames = all.filter((m) => /comingSoon: true/.test(m[3]));
  // A drawn book is a folder with a cover.svg, or cover.webp once redrawn. /assets/books/painted/ holds the
  // six-page books' painted pictures (29 Sep 2026), and is not a book.
  // a limited-time book (season: …) is never on the website's strip
  const seasonal = [...readFileSync(APP + "/public/library.html", "utf8").matchAll(/season: \{[^}]*\}, title: "[^"]+"[^\n]*\n\s*cover: "(\/assets\/books\/[a-z-]+\/cover\.(?:svg|webp))"/g)].map((m) => m[1]);
  const books = (readFileSync(APP + "/public/library.html", "utf8").match(/\/assets\/books\/[a-z-]+\/cover\.(?:svg|webp)/g) || []).filter((v, i, a) => a.indexOf(v) === i && !seasonal.includes(v));
  const sounds = JSON.parse((sona.match(/const ALL_SOUNDS = (\[[^\]]*\]);/) || [, "[]"])[1]);
  ok("the parent page's game count is the catalog's", games.length >= 6 && new RegExp('<span class="n">' + games.length + "</span> games\\.").test(parents), games.length);
  ok("…and its game strip shows every one of them", (parents.match(/<li class="tile g">/g) || []).length === games.length &&
    games.every((g) => parents.includes("<span>" + g[2].replace(/'/g, "&rsquo;") + "</span>")), games.map((g) => g[2]).filter((n) => !parents.includes("<span>" + n + "</span>")).join(", "));
  const gameTiles = (parents.match(/<li class="tile g">[\s\S]*?<\/li>/g) || []).join("");
  ok("…and not one game it shows as Coming soon", parkedGames.every((g) => !gameTiles.includes("<span>" + g[2].replace(/'/g, "&rsquo;") + "</span>") && !gameTiles.includes("/assets/games/" + g[1] + ".svg")),
    parkedGames.filter((g) => gameTiles.includes("<span>" + g[2] + "</span>")).map((g) => g[2]).join(", "));
  // THE BOOKS OPEN ON A DATE (27 Sep 2026; every queued one on Fri 9 Oct,
  // 1 Oct 2026). The strip holds every twelve-page book, each tile carrying
  // the day the bookshelf opens it, and the page counts only the open ones
  // and tags the rest "Coming", worked out on the phone from those days
  // (landingtest plays it), so it is never ahead of the shelf.
  const lib = readFileSync(APP + "/public/library.html", "utf8");
  const shelfDays = [...lib.matchAll(/\{ sound: "\w+", emoji: "[^"]*", (?:opens: "([\d-]+)", )?title: "[^"]+"[^\n]*\n\s*cover: "\/assets\/books\/([a-z-]+)\/cover\.(?:svg|webp)"/g)].map((m) => ({ slug: m[2], opens: m[1] || "" }));
  const tileDay = (slug) => (parents.match(new RegExp('<li class="tile b"(?: data-opens="([\\d-]+)")?><img src="/assets/books/' + slug + '/cover\\.(?:svg|webp)"')) || [null, null]);
  ok("its book strip is the bookshelf's, a book for every sound, each tile with the day the shelf opens it",
    books.length >= sounds.length && shelfDays.length === books.length && (parents.match(/<li class="tile b"/g) || []).length === books.length &&
    shelfDays.every((b) => tileDay(b.slug)[0] && (tileDay(b.slug)[1] || "") === b.opens),
    shelfDays.filter((b) => !tileDay(b.slug)[0] || (tileDay(b.slug)[1] || "") !== b.opens).map((b) => b.slug).join(", "));
  ok("…and its book count is only the open ones, worked out from those days",
    /<span class="n" id="bookCount">\d+<\/span> picture books\./.test(parents) && /\$\("bookCount"\)/.test(parents) && !/a picture book for every sound/.test(parents));
  // THE CLINICIANS' PAGE CARRIES THE SAME STRIPS (Travis, 25 Nov 2026: "at
  // one point we had a carousel of the games and books going across the
  // screen", in place of "Home practice is the hard part"). Tile for tile and
  // count for count the parent page's, so every pin above holds for it too.
  const tiles = (t) => (t.match(/<li class="tile [gb]"[^>]*><img [^>]*><span>[^<]*<\/span><\/li>/g) || []).join("\n");
  const counts = (t) => (t.match(/<span class="n">\d+<\/span> games\. <span class="n" id="bookCount">\d+<\/span> picture books\./) || [""])[0];
  ok("the clinicians' page shows the parent page's games and books strips, tile for tile, with the same counts",
    tiles(slps).length > 1000 && tiles(slps) === tiles(parents) && counts(slps) !== "" && counts(slps) === counts(parents) &&
    /id="library"/.test(slps) && !/Home practice is the hard part/.test(slps) && /\$\("bookCount"\)/.test(slps), counts(slps) + " / " + counts(parents));
  ok("…and the sounds answer names all " + sounds.length, new RegExp(sounds.length + " speech sounds: P, B, M, N, T, D, K, G, F, V, S, Z, SH, CH, J, L, R, and both TH sounds").test(pShown));

  const slpHeadline = (slps.match(/<h1\b[^>]*>([\s\S]*?)<\/h1>/) || ["", ""])[1]
    .replace(/<[^>]+>/g, "").replace(/&rsquo;/g, "’").replace(/\s+/g, " ").trim();
  ok("the clinician page's headline, tab title and shared card carry the new message",
    // Travis, 25 Nov 2026: "a more compelling headline", then "speech
    // homework kids ask for"; 26 Nov 2026: "give families speech homework
    // they'll actually use".
    slpHeadline === "Give families speech homework they’ll actually use." &&
    /<title>[^<]*give families speech homework they’ll actually use[^<]*<\/title>/i.test(slps) &&
    /og:title" content="Give families speech homework they’ll actually use\."/.test(slps) &&
    /twitter:title" content="Give families speech homework they’ll actually use\."/.test(slps));
  // A parent's real App Store review (Travis, 25 Nov 2026): her own words,
  // cut short at the "…" to two lines, never a word changed.
  ok("the clinician page carries Lindi's App Store review in her own words, cut at an ellipsis, named as a parent's review",
    /<figure class="hero-quote" id="heroQuote">/.test(slps) &&
    /<p class="qt">Makes practicing fun!<\/p>/.test(slps) &&
    /<blockquote><p>This app has been so helpful for my 3 year old\. She has improved so much&hellip;<\/p><\/blockquote>/.test(slps) &&
    /<figcaption><b>Lindi<\/b>, parent &middot; App Store review<\/figcaption>/.test(slps));
  // Travis, 25 Nov 2026: "Let's add the testimonial to the opt-in page too":
  // the Black Friday opt-in carries the same figure, letter for letter.
  {
    const fig = (html) => (html.match(/<figure class="hero-quote" id="heroQuote">[\s\S]*?<\/figure>/) || [""])[0];
    const bfHtml = readFileSync(APP + "/public/bf.html", "utf8");
    ok("the Black Friday opt-in carries Lindi's review, the plans page's figure letter for letter",
      fig(slps) !== "" && fig(bfHtml) === fig(slps) && /<div class="wrap hero hero-q">/.test(bfHtml));
  }
  const slpLede = (slps.match(/<p class="lede"[^>]*>([\s\S]*?)<\/p>/) || ["", ""])[1];
  // Travis, 14 Nov 2026: a benefit "that is not like the community"; the
  // session-planning line waits until the planner is built.
  // Travis, 14 Nov 2026: "auto plan lessons", not "draft homework with AI".
  // 17 Nov 2026 (SLPCLEAN1): the AI plans in-session activities now; the
  // homework draft is gone, so the lede no longer says "home practice".
  // SLPPRO1 (the same evening): Session games, Sona's own games in session.
  ok("the clinician lede presents Sona games in session, family links and seeing who practiced",
    /^Play Sona games in your sessions, share the app with clients, and see who practiced at home\.$/.test(slpLede.trim()) && !/with AI|auto-plan/i.test(slpLede) &&
    !/community/i.test(slpLede));
  const header = (slps.match(/<header>[\s\S]*?<\/header>/) || [""])[0].replace(/<!--[\s\S]*?-->/g, "");
  // Travis, 14 Nov 2026: "top right, get rid of how it works".
  ok("the clinician header has the logo and Sign in, no How it works",
    (header.match(/<a\b/g) || []).length === 2 && /<a class="signin" href="\/slp-login\.html">Sign in<\/a>/.test(header) &&
    !/How it works/.test(header));
  ok("a parent who lands here is pointed to /for-parents",
    (slps.match(/<a\b[^>]*href="\/for-parents"/g) || []).length === 1);
  // BUYNOW1 (Travis, 25 Nov 2026): every buy button opens Stripe's checkout,
  // never a sign-in email first and never the dashboard on the way.
  ok("clinician signup opens Stripe's checkout: /api/slp/checkout for a new visitor, /api/slp/plan (Cancel back to /plans) for a signed-in one, no sign-in email first",
    /fetch\("\/api\/slp\/checkout"/.test(slps) && /fetch\("\/api\/slp\/plan", \{/.test(slps) && /back: "plans"/.test(slps) &&
    !/\/api\/slp\/auth\/request|location\.assign\("\/slp\.html"\)/.test(slps) && !/free-dashboard/.test(slps) &&
    !/#premium|APP_STORE|APP_READY/.test(slps) &&
    // GHLEXIT1 (24 Nov 2026): the one App Store link is Sona Premium's own
    // button, the $9.99 plan Apple sells in the app; nothing else sends a
    // clinician there (Sona Lite's: Sona Premium in the app).
    (slps.match(/apps\.apple\.com/g) || []).length === 1 && /<a class="btn ghost" id="appGo" href="https:\/\/apps\.apple\.com\/[^"]+">Get it on the App Store<\/a>/.test(slps));
  const form = (slps.match(/<form class="signup" id="signup"[\s\S]*?<\/form>/) || [""])[0];
  // No email box since 26 Nov 2026 (Travis: "Remove the email entry on the
  // checkout page"): the one button opens Stripe, whose page asks for it.
  ok("the clinician form is one button and nothing to type: Stripe asks for the email",
    (form.match(/<button\b/g) || []).length === 1 &&
    !/<input\b/.test(form) && !/<select\b/.test(form) && !/<textarea\b/.test(form) && !/id="fEmail"/.test(slps) &&
    (slps.match(/<form\b/g) || []).length === 1 && !/id="startModal"/.test(slps));
  ok("the closing clinician button starts the trial through the existing checkout",
    slps.includes('$("finalGo").onclick = function () { buyOrAsk(PICK || "pro"); };') &&
    /id="finalGo" type="button">Start your free trial<\/button>/.test(slps) && !/Get the free dashboard/.test(slps));
  // The main button names the trial duration and the plan card shows the price.
  {
    const cl = readFileSync(APP + "/lib/caseload.ts", "utf8");
    const price = /export const PRO_PRICE = "([^"]+)"/.exec(cl)[1], per = /export const PRO_PER = "([^"]+)"/.exec(cl)[1], days = /export const PRO_TRIAL_DAYS = (\d+)/.exec(cl)[1];
    ok("the main clinician button names the trial duration, with the price on the plan card",
      form.includes('aria-describedby="fTerms fNext">Start Your ' + days + '-Day Free Trial!</button>') &&
      form.includes('id="fTerms" hidden></p>') && slps.includes('<b>' + price + '</b> ' + per + '</p>'));
  }
  ok("…and says the next step is Stripe's checkout (BUYNOW1)",
    /id="fNext">Secure checkout with Stripe\.</.test(form));
  const heroR = (slps.match(/<div class="hero-r"[\s\S]*?<\/section>/) || [""])[0];
  ok("the clinician hero shows Echo and a Fruit Slice game screen without sample caseload data",
    /<img class="mascot" src="\/assets\/site\/echo\.webp"/.test(heroR) && /<img src="\/assets\/site\/slice\.webp"/.test(heroR) &&
    !/Your caseload this week|>\s*\d+%\s*</.test(heroR));
  // The cards are rendered from tools/og (render-og.mjs) and carry no price:
  // a figure in a picture outlives the price.
  const ogSrc = readFileSync(APP + "/tools/og/og-slp.html", "utf8").replace(/<!--[\s\S]*?-->/g, "");
  ok("the plans page's share picture offers the trial, without the free dashboard, the community, or misstating Rachel's credentials",
    /Start your free trial/.test(ogSrc) && !/free dashboard|community/i.test(ogSrc) &&
    !/\bCCC\b|certified|licensed pediatric SLP/i.test(ogSrc) && (!/Rachel/.test(ogSrc) || /Rachel, MS, CF-SLP/.test(ogSrc)));
  ok("the share picture carries no dollar price", !/\$\s*\d/.test(ogSrc));

  // THE FAMILY APP OPENS / ON EVERY LAUNCH: the page's first script sends it
  // home (and the clinicians' app to the dashboard), and the page's own
  // script stands down once it has.
  const guard = (t) => ((t.match(/<head>\s*<meta charset="utf-8" \/>\s*<script>([\s\S]*?)<\/script>/) || [])[1] || "");
  ok("the clinician homepage's first script is the guard that sends the family app home and the clinicians' app to the dashboard",
    guard(slps).length > 200 && /SonaSLPApp/.test(guard(slps)) && /location\.replace\("\/today\.html"\)/.test(guard(slps)) && /location\.replace\("\/slp\.html"\)/.test(guard(slps)));
  ok("…and its own script stands down when the guard has sent the app away", /if \(window\.__sonaFamilyRedirect\) return;/.test(slps));
}

// ── found by search and by AI assistants, as a page for parents (22 Oct 2026) ──
// Travis: a parent asking ChatGPT or Google how to do speech practice at home
// should hear about Sona, and "speaksona.com is only for parents. I don't
// want to target therapists at all". Each pin is one way that could quietly
// stop being true.
{
  const strip = (t) => t.replace(/<!--[\s\S]*?-->/g, " ").replace(/\/\*[\s\S]*?\*\//g, " ").replace(/(^|[^:"'\\])\/\/[^\n]*/g, "$1");
  const parents = readFileSync(APP + "/public/parents.html", "utf8");
  const slps = readFileSync(APP + "/public/for-slps.html", "utf8");
  const NOINDEX = /<meta name="robots" content="noindex"/;
  // FINDABLE AGAIN (Travis, 12 Nov 2026: "Yes, findable").
  ok("the clinician page is NOT noindex: search may find it", !NOINDEX.test(slps));
  ok("…and so are the Speech Check, /try and the old /families page",
    NOINDEX.test(readFileSync(APP + "/public/check.html", "utf8")) && NOINDEX.test(readFileSync(APP + "/public/try.html", "utf8")) &&
    /robots: \{ index: false \}/.test(readFileSync(APP + "/app/families/page.tsx", "utf8")));
  ok("the parent page is not", !NOINDEX.test(parents));
  // No page a parent reads, and no email a parent gets, links to the
  // clinician side. The clinician pages themselves are not a parent's, and
  // neither is Settings' clinician card: it shows only for a profile set up
  // as a clinician (role "slp", through /onboarding.html?slp=1, which nothing
  // links to) and never in the iPhone app.
  // parents.html is checked above: exactly one footer link, nothing else.
  const CLIN = new Set(["for-slps.html", "start.html", "bf.html", "discount.html", "slp.html", "slp-login.html", "settings.html", "parents.html"]);
  const TO_CLIN = /href=["'](https?:\/\/(www\.)?speaksona\.com)?\/(for-slps|slp-login|slps\b|slp\.html|slp["'?#])/;
  const fam = pages.filter((f) => !CLIN.has(f) && TO_CLIN.test(strip(readFileSync(APP + "/public/" + f, "utf8"))))
    .concat(["app/families/page.tsx", "app/terms/page.tsx", "app/support/page.tsx", "app/privacy/page.tsx", "app/layout.tsx", "lib/nurture.ts", "lib/report.ts", "lib/revenuecat.ts"]
      .filter((f) => existsSync(APP + "/" + f) && TO_CLIN.test(strip(readFileSync(APP + "/" + f, "utf8")))));
  ok("no family page or family email links to the clinician side", fam.length === 0, fam.join(", "));

  // robots: every crawler welcome, the AI assistants' by name, and no
  // noindex page blocked (a blocked crawler never reads the noindex).
  const robots = strip(readFileSync(APP + "/app/robots.ts", "utf8"));
  ok("robots.txt names the AI assistants' crawlers", ["GPTBot", "OAI-SearchBot", "ClaudeBot", "PerplexityBot", "Google-Extended"].every((b) => robots.includes('"' + b + '"')));
  ok("…blocks only the API and the admin pages", /const OFF = \["\/api\/", "\/admin\/"\];/.test(robots) && !/slp|join|try|families|check|founders|leads/.test(robots));
  ok("…and points at the sitemap, on the address that answers", /sitemap: "https:\/\/www\.speaksona\.com\/sitemap\.xml"/.test(robots) &&
    /const BASE = "https:\/\/www\.speaksona\.com";/.test(readFileSync(APP + "/app/sitemap.ts", "utf8")));
  // The sitemap lists both canonical landing pages and skips private pages
  // (/plans is the same page as the root, so it is not listed twice).
  const urls = (readFileSync(APP + "/app/sitemap.ts", "utf8").match(/url: `\$\{BASE\}[^`]*`/g) || []).map((u) => u.slice(13, -1));
  ok("the sitemap starts at the root", urls[0] === "/", urls.join(" "));
  ok("…lists /for-parents second and excludes private, noindex and app pages",
    urls.length > 1 && urls[1] === "/for-parents" && urls.every((u) => ["/", "/for-parents", "/privacy.html", "/terms"].includes(u)), urls.join(" "));

  // llms.txt: what an AI assistant reads about Sona. Everything the route can
  // send is its string literals, so the whole file is scanned, comments out.
  const llms = strip(readFileSync(APP + "/app/llms.txt/route.ts", "utf8"));
  ok("llms.txt names Rachel in the settled words", llms.includes("Built with Rachel, MS, CF-SLP, a pediatric speech-language pathologist in her clinical fellowship."));
  ok("…speaks to parents only: no clinician, caseload or dashboard",
    !/caseload|dashboard|clinician|for-slps|SLPA?\b(?<!CF-SLP)/.test(llms.replace(/CF-SLP/g, "")));
  ok("…never quotes a dollar figure or a count of games or books", !/\$\s?\d/.test(llms.replace(/\$\{cost\}/g, "")) && !/\d+ (games|picture books|books)/.test(llms));
  // The parent page's three cost answers, in order (free / app only / web
  // sales), are llms.txt's three, chosen by the same switches in the same
  // order. A reworded answer on either side fails, never passes empty.
  const COST = /"(Right now, all of Sona is free[^"]*|Sona is free to download\. Sona Premium[^"]*)"/g;
  const pCost = [...parents.matchAll(COST)].map((m) => m[1]), lCost = [...llms.matchAll(COST)].map((m) => m[1]);
  ok("…and its cost line is the parent page's, chosen by the same switches",
    /import \{ FREE_MODE, WEB_SALES \} from "@\/lib\/pricing"/.test(llms) &&
    /FREE_MODE\s*\?\s*"Right now/.test(llms) && /: !WEB_SALES\s*\?\s*"Sona is free to download\. Sona Premium opens every game and every book\. You buy/.test(llms) &&
    pCost.length === 3 && JSON.stringify(pCost) === JSON.stringify(lCost), pCost.length + " vs " + lCost.length);
  // Its sounds line is the parent page's, which is pinned to ALL_SOUNDS above.
  const a2 = ((parents.match(/<p class="a" id="a2"[^>]*>([^<]*)<\/p>/) || [])[1] || "").replace(/&ldquo;|&rdquo;/g, '"');
  ok("…and its sounds line is the parent page's, word for word", a2.length > 40 && llms.includes(a2), a2);

  // The labels in the page's head: they parse, they are the app, and they
  // carry no price.
  const ld = (parents.match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/) || [])[1];
  let items = [];
  try { items = JSON.parse(ld); } catch (e) {}
  const app = items.find((x) => x["@type"] === "MobileApplication") || {};
  ok("the parent page carries schema.org labels that parse", items.length === 3 && !!items.find((x) => x["@type"] === "Organization"));
  ok("…the app's with the App Store address and Rachel's settled line",
    app.installUrl === "https://apps.apple.com/us/app/sona-speech/id6785755867" &&
    (app.description || "").includes("Built with Rachel, MS, CF-SLP, a pediatric speech-language pathologist in her clinical fellowship."));
  ok("…and no price, offer or rating", !/"(offers|price|aggregateRating)"/.test(ld || ""));
}

// ── The clinicians' plans page (/plans): its prices and its privacy promises ──
// Sona Pro and Sona Clinic (Travis, 17 Nov 2026). The page is static and
// cannot import lib/caseload.ts, so every figure it prints is held here to
// the constants checkout charges: a price on the page that is not the price
// at Stripe is the one thing it may never show.
// SONA CLINIC IS HIDDEN, NOT DELETED (SLPSITE1, Travis, 18 Nov 2026: "i
// actually wanna get rid of the 99 or hide it for now"): one switch, two
// copies, as APP_READY's are: CLINIC_ON in lib/caseload.ts and var CLINIC_ON
// in for-slps.html. While it is off the Clinic card waits in a <template>,
// still held to its figures here so the switch brings back the true card,
// and nothing on the page names Sona Clinic or $99.
{
  const slps = readFileSync(APP + "/public/for-slps.html", "utf8").replace(/<!--[\s\S]*?-->/g, "");
  const shown = slps.replace(/<script[\s\S]*?<\/script>/g, "").replace(/<style[\s\S]*?<\/style>/g, "");
  const cl = readFileSync(APP + "/lib/caseload.ts", "utf8");
  const libOn = (cl.match(/^export const CLINIC_ON = (true|false);/m) || [])[1];
  const pageOn = (slps.match(/\bvar CLINIC_ON = (true|false);/) || [])[1];
  ok("one Sona Clinic switch, two copies that agree: lib/caseload.ts CLINIC_ON and /plans' var CLINIC_ON (" + libOn + ", " + pageOn + ")",
    !!libOn && libOn === pageOn && (slps.match(/\bvar CLINIC_ON = /g) || []).length === 1, "lib " + libOn + ", page " + pageOn);
  const CLINIC_ON = libOn === "true";
  const tpl = (shown.match(/<template id="planClinicTpl">[\s\S]*?<\/template>/) || [""])[0];
  // What a visitor can meet with the switch off: the page without the
  // template's inert contents (a <template> is not on the page).
  const live = CLINIC_ON ? shown : shown.replace(tpl, "");
  const flat = shown.replace(/<[^>]+>/g, " ").replace(/&rsquo;/g, "'").replace(/\s+/g, " ");
  const liveFlat = live.replace(/<[^>]+>/g, " ").replace(/&rsquo;/g, "'").replace(/\s+/g, " ");
  ok("the Sona Clinic card waits in a <template>, and the switch on is what puts it on the page",
    !!tpl && tpl.includes('<article class="plan" id="planClinic">') && (shown.match(/id="planClinic"/g) || []).length === 1 &&
    /if \(CLINIC_ON\) \{\s*var tpl = \$\("planClinicTpl"\);\s*if \(tpl && tpl\.content\) \$\("plans"\)\.appendChild\(tpl\.content\.cloneNode\(true\)\);\s*\$\("plans"\)\.className = "plans";/.test(slps) &&
    /<div class="plans" id="plans">/.test(shown));
  if (!CLINIC_ON) {
    const head = (slps.match(/<head>[\s\S]*?<\/head>/) || [""])[0].replace(/<script[\s\S]*?<\/script>/g, "");
    ok("while the switch is off, nothing on /plans names Sona Clinic or $99: not the page, its title, its description or its shared card",
      !/Sona Clinic|\$99(?![.\d])|Clinic plan/.test(liveFlat + " " + head), (liveFlat.match(/.{0,60}(Sona Clinic|\$99(?![.\d])|Clinic plan).{0,40}/) || [""])[0]);
    // GHLEXIT1 (24 Nov 2026): two plans, Sona Lite (the App Store's Sona
    // Premium, for the clinician's own sessions) and Sona Pro, under one heading.
    ok("…and its pricing is Sona Lite and Sona Pro, under 'Pick your plan.'",
      (live.match(/<article class="plan\b/g) || []).length === 2 && /<article class="plan" id="planApp">/.test(live) && /<article class="plan best" id="planPro">/.test(live) &&
      !/data-plan="clinic"/.test(live) && /<h2 id="pricingH">Pick your plan\.<\/h2>/.test(shown) &&
      /\$\("pricingH"\)\.textContent = "Pick your plan\.";/.test(slps));
  }
  const K = {};
  for (const m of cl.matchAll(/^export const ((?:PRO|CLINIC)_[A-Z_]+) = ([^;]+?)(?: as const)?;/gm)) K[m[1]] = m[2].trim();
  const val = (k) => { const v = K[k]; return v === undefined ? undefined : /^"/.test(v) ? JSON.parse(v) : /^\d+$/.test(v) ? Number(v) : val(v); };
  const PRO = { name: val("PRO_NAME"), price: val("PRO_PRICE"), days: val("PRO_TRIAL_DAYS") };
  const CLINIC = { name: val("CLINIC_NAME"), price: val("CLINIC_PRICE"), days: val("CLINIC_TRIAL_DAYS"), seats: val("CLINIC_SEATS") };
  ok("lib/caseload.ts holds both plans' figures (" + [PRO.price, CLINIC.price, PRO.days, CLINIC.seats].join(", ") + ")",
    PRO.name === "Sona Pro" && CLINIC.name === "Sona Clinic" && /^\$\d/.test(PRO.price) && /^\$\d/.test(CLINIC.price) && PRO.days > 0 && CLINIC.days === PRO.days && CLINIC.seats > 1,
    JSON.stringify([PRO, CLINIC]));
  ok("the plans page offers a trial, never a free dashboard or a community",
    !/free dashboard|community/i.test(shown) && /<section class="wrap pricing" id="pricing"/.test(shown));
  const card = (id) => (shown.match(new RegExp('<article class="plan(?: best)?" id="' + id + '">[\\s\\S]*?<\\/article>')) || [""])[0];
  const pro = card("planPro"), clinic = card("planClinic");
  const terms = (p) => p.days + " days free, then " + p.price + " a month. Card required. Cancel during the trial and you pay nothing. One free trial per clinician.";
  // Under the buttons, only "Cancel anytime." (Travis, 25 Nov 2026: "Literally just have it say like cancel anytime").
  ok("the Sona Pro card: its name, its price a month (lib/caseload's), and \"Cancel anytime.\" under its button",
    pro.includes("<h3>" + PRO.name + "</h3>") && pro.includes("<b>" + PRO.price + "</b> a month") && pro.includes('<p class="terms" id="proTerms">Cancel anytime.</p>') &&
    /<button class="btn" type="button" data-plan="pro" id="proGo">Try Sona Pro free<\/button>/.test(pro), pro.slice(0, 300));
  ok("the Sona Clinic card: the same, and its " + CLINIC.seats + " seats",
    clinic.includes("<h3>" + CLINIC.name + "</h3>") && clinic.includes("<b>" + CLINIC.price + "</b> a month") && clinic.includes('<p class="terms">' + terms(CLINIC) + "</p>") &&
    clinic.includes("for up to " + CLINIC.seats + " clinicians, you included") && /<button class="btn" type="button" data-plan="clinic">Try Sona Clinic free<\/button>/.test(clinic), clinic.slice(0, 300));
  // The owner's view is two counts per clinician (Travis, 17 Nov 2026), and
  // the card says what it never shows.
  ok("…whose clinic view is counts per clinician, never a child's name",
    /See how many children each clinician has on Sona and how many practiced this week\. Never a child&rsquo;s name\./.test(clinic));
  // Printed exactly as charged: never rounded, never "$99.00", never split
  // per clinician. The one other figure is what parents pay, below.
  const figures = [...flat.matchAll(/\$\d[\d,.]*\d|\$\d/g)].map((m) => m[0]);
  // Share & earn's two figures (GHLEXIT1) are lib/referral.ts's: what one
  // paying therapist earns, and three of them.
  const rf = readFileSync(APP + "/lib/referral.ts", "utf8");
  const REF_PAY = (/export const REFERRAL_PAY = "([^"]+)"/.exec(rf) || [])[1], REF_CENTS = Number((/export const REFERRAL_CENTS = (\d+)/.exec(rf) || [])[1]);
  const REF3 = "$" + (3 * REF_CENTS / 100);
  ok("every price on the page is one checkout charges (or the parents' and Sona Lite's $9.99, or Share & earn's)", figures.length >= 4 &&
    figures.every((f) => [PRO.price, CLINIC.price, "$9.99", REF_PAY, REF3].includes(f)) && !/\$20\b|\$100\b|\$99\.00|\$[\d.]+ (a|per|each) clinician|a clinician a month/.test(flat), figures.join(" "));
  // WHAT PARENTS PAY (Travis, 17 Nov 2026), only where it is true: hidden
  // until /api/charter answers that families are paying. "$9.99", never
  // "$10"; App Store Connect owns the figure (NATIVE.md).
  // The yellow box of what parents pay is gone (Travis, 25 Nov 2026: "remove the yellow box and the copy in it").
  ok("no parents' price box under Sona Pro, and no /api/charter call for it",
    !/parent-price|parentPrice/.test(slps) && !/\/api\/charter/.test(slps));
  // THE SONA PRO LINES (Travis, 25 Nov 2026), in this order.
  ok("the Sona Pro card's four lines: Sona Lite, unlimited client accounts, the SLP dashboard, and Share & earn with a gift",
    /<li>Everything in Sona Lite<\/li>\s*<li>Unlimited accounts for clients<\/li>\s*<li>SLP dashboard to track at-home practice<\/li>\s*<li class="gift">Share &amp; earn <a href="#earn">\$8 a month<\/a> for each SLP you bring<\/li>/.test(pro) && !/Bonus/.test(pro));
  // SONA LITE, FOR THE CLINICIAN'S OWN SESSIONS (GHLEXIT1, Travis, 24 Nov
  // 2026: "$9.99/mo for just the kids app ... for the slp/slpa to use in
  // sessions", named so it is plainly not Pro). It is the Sona Premium Apple
  // sells in the app, as to a family, and the card says so: the page links
  // the App Store (the same listing the emails use) and promises no trial;
  // the free days, if any, are App Store Connect's to show.
  const app = card("planApp");
  const APP_URL = (/export const APP_URL = "([^"]+)"/.exec(readFileSync(APP + "/lib/nurture.ts", "utf8")) || [])[1];
  ok("the Sona Lite card: the kids' app at $9.99 a month, its button the App Store listing, billed by Apple and named there, no trial promised and no plan button",
    app.includes("<h3>Sona Lite</h3>") && app.includes("<b>$9.99</b> a month") && !!APP_URL && app.includes('href="' + APP_URL + '"') &&
    app.includes('<p class="terms" id="appTerms">Cancel anytime.</p>') && !/free|trial|data-plan/i.test(app) &&
    /<li>Everything in Sona Lite<\/li>/.test(card("planPro")), app.slice(0, 300));
  // SHARE & EARN ON THE PAGE (GHLEXIT1; REFER1's rule, in the dashboard's
  // own words): three paying therapists earn more than Sona Pro costs.
  const earn = (shown.match(/<section class="earn" id="earn"[\s\S]*?<\/section>/) || [""])[0];
  ok("Share & earn: lib/referral's " + REF_PAY + " a month and three of it, " + REF3 + ", which is more than Sona Pro's " + PRO.price,
    !!REF_PAY && earn.includes("<b>" + REF_PAY + "</b>") && earn.includes("<b>" + REF3 + "</b>") && 3 * REF_CENTS > Number(String(PRO.price).replace(/[^\d]/g, "")) &&
    /It starts once their free trial ends and they pay\. Speech therapists only: families never count\./.test(earn) && /not a discount/.test(earn), earn.slice(0, 200));
  // BLACK FRIDAY (BF1, Travis, 24 Nov 2026: 50% off Sona Pro for 3 months,
  // no free trial, until Sunday 11:59 PM Mountain). One end, three copies
  // that must agree (lib/caseload.ts, bf.html, this page), and the figures
  // each page prints are lib/caseload's: $19.99 less $10 is the $9.99.
  {
    const bfPage = readFileSync(APP + "/public/bf.html", "utf8");
    const END = /export const BF_ENDS_AT = (Date\.UTC\([^)]*\));/.exec(cl);
    const pageEnd = (t) => (/var BF_ENDS_AT = (Date\.UTC\([^)]*\));/.exec(t) || [])[1];
    const bfPrice = (/export const BF_PRICE = "([^"]+)"/.exec(cl) || [])[1], bfMonths = Number((/export const BF_MONTHS = (\d+)/.exec(cl) || [])[1]);
    const bfOff = Number((/export const BF_OFF_CENTS = (\d+)/.exec(cl) || [])[1]), proCents = Number((/export const PRO_CENTS = (\d+)/.exec(cl) || [])[1]);
    ok("Black Friday ends at one instant: Sunday 29 Nov 2026, 11:59 PM Mountain, in lib/caseload, the opt-in and /plans' mode",
      !!END && END[1] === "Date.UTC(2026, 10, 30, 6, 59, 0)" && pageEnd(bfPage) === END[1] && pageEnd(slps) === END[1] &&
      eval(END[1]) === Date.parse("2026-11-30T06:59:00Z"), [END && END[1], pageEnd(bfPage), pageEnd(slps)].join(" | "));
    ok("…its price is exact: " + PRO.price + " less " + bfOff + "¢ is " + bfPrice + ", for " + bfMonths + " months",
      proCents - bfOff === 999 && bfPrice === "$9.99" && bfMonths === 3);
    const bfShown = bfPage.replace(/<!--[\s\S]*?-->/g, "").replace(/<script[\s\S]*?<\/script>/g, "").replace(/<[^>]+>/g, " ").replace(/&rsquo;/g, "'").replace(/\s+/g, " ");
    // Travis, 25 Nov 2026: "not have anything about pricing in the email
    // collection": the opt-in only takes the email; the figures are /plans'.
    ok("the Black Friday opt-in leads with the practice, says when the deal ends, and shows no price, trial, or unsubscribe line",
      bfShown.includes("Give families speech homework they’ll actually use. Kids say their sound to play. Free for every family on your caseload.") && !/half off/i.test(bfPage) &&
      bfShown.includes("Ends Sunday, November 29 at 11:59 PM Mountain.") && !/\$\d/.test(bfShown) &&
      !/free trial|days free|email you about|Unsubscribe anytime/i.test(bfShown), bfShown.slice(0, 300));
    const cmForm = readFileSync(APP + "/app/cybermonday/opt-in-form.tsx", "utf8");
    const home = readFileSync(APP + "/public/start.html", "utf8");
    ok("the homepage and Cyber Monday signup have no line under Get Started",
      !/Unsubscribe anytime|email you about Sona|cm-optin-consent|id="oMail"/.test(cmForm + home));
    // One word for the deal across the funnel (Travis, 25 Nov 2026: the
    // emails, the buttons and the checkout say "50% off"), and a share card
    // that never promises free days the deal does not give.
    const descs = (slps.match(/<meta (?:name|property)="(?:description|og:description|twitter:description)" content="[^"]*"/g) || []);
    ok("/plans never says \"half off\" (every step says \"50% off\"), and its share text promises no free days",
      !/half off/i.test(slps) && descs.length === 3 && descs.every((d) => !/days free|free trial/i.test(d)), descs.join(" | "));
    // THE OPT-IN'S TOP ON /plans (Travis, 25 Nov 2026: "this same vibe and
    // copy on the checkout page too"): the words are bf.html's, letter for letter.
    const bfWord = (re, t) => (re.exec(t) || [])[1];
    ok("/plans' Black Friday top uses the opt-in's exact tag, headline, line and end",
      /"Black Friday \\u00b7 for SLPs and SLPAs"/.test(slps) && bfWord(/id="bfTag">([^<]+)</, bfPage) === "Black Friday · for SLPs and SLPAs" &&
      slps.includes('$("heroH").textContent = "' + bfWord(/id="bfH">([^<]+)</, bfPage) + '"') &&
      bfWord(/id="bfSub"[^>]*>([^<]+)</, slps) === bfWord(/id="bfSub">([^<]+)</, bfPage) &&
      bfWord(/id="bfEnds"[^>]*>([^<]+)</, slps) === bfWord(/id="bfEnds">([^<]+)</, bfPage));
    ok("…after the end it says so, with no price, and its box leads to the ordinary plans",
      /\$\("bfH"\)\.textContent = "Black Friday is over\.";/.test(bfPage) && !/\$\("bfSub"\)\.textContent/.test(bfPage) &&
      /location\.assign\(\(bf \? "\/blackfriday\/plans" : "\/plans"\) \+ location\.search\)/.test(bfPage));
    ok("…a week's page: noindex, and the native apps never see it (the same guard first)",
      /<meta name="robots" content="noindex"/.test(bfPage) && bfPage.indexOf("SonaSLPApp") > 0 && bfPage.indexOf("SonaSLPApp") < bfPage.indexOf("<title>"));
    const bar = (shown.match(/<div class="bf-bar" id="bfBar" hidden>[\s\S]*?<\/div>\s*<\/div>/) || [""])[0];
    const deal = (shown.match(/<p class="bf-deal" id="bfDeal" hidden>[\s\S]*?<\/p>/) || [""])[0];
    ok("/plans' Black Friday mode: a bar and a line on the Sona Pro card, hidden in the markup, shown on this page wherever it is served until the end",
      bar.includes("Sona Pro is " + bfPrice + " a month for your first " + bfMonths + " months.") && pro.includes('id="bfDeal"') &&
      // Two lines, no "No free trial on this deal." (Travis, 25 Nov 2026)
      deal.includes(bfPrice + " a month for " + bfMonths + " months, then " + PRO.price + ".</span><span>Ends Sunday 11:59 PM Mountain.</span>") && !/free trial/i.test(deal) &&
      /try \{ BF = Date\.now\(\) < BF_ENDS_AT; \}/.test(slps));
    // Travis, 25 Nov 2026: $19.99 struck out with $9.99 beside it; the hero's terms line goes.
    ok("…the Sona Pro price shows " + PRO.price + " struck out, then " + bfPrice + ", and the hero's terms line is hidden",
      pro.includes('<s class="was" id="proWas" hidden>' + PRO.price + ' a month</s> <b>' + PRO.price + '</b> a month') &&
      /\$\("fTerms"\)\.hidden = true; \$\("proWas"\)\.hidden = false; proPrice\.textContent = "\$9\.99";/.test(slps) &&
      !/BF_TERMS|BF_PRO_TERMS/.test(slps) && /var BF_LABEL = "Get Sona Pro at 50% off";/.test(slps));
  }
  // 18 Nov 2026 (review): the pick is {plan, at}, written only once it is
  // acted on (a sent email, or a signed-in visitor), and counts for an hour.
  ok("a plan button buys its plan: Stripe at once when signed in or an email is in the box, else the one form; no pick is left for the dashboard",
    /planBtns\[b\]\.onclick = function \(\) \{ buyOrAsk\(this\.getAttribute\("data-plan"\)\); \};/.test(slps) &&
    /var planBtns = document\.querySelectorAll\("\[data-plan\]"\);/.test(slps) && !/sona\.slp\.wantplan/.test(slps) &&
    !/\/api\/slp\/plan/i.test(shown));
  // SLPSITE1 (18 Nov 2026): the dashboard sells nothing, so the email link
  // is the way to checkout, for a LOCKED account too, but only when a plan is
  // remembered: the trial form remembers Sona Pro, never over a button's pick.
  ok("…and the Pixel hears it only as the page leaves for Stripe: the Lead, or InitiateCheckout after the opt-in's Lead",
    // GHLEXIT1: after the opt-in at / counted the Lead, the checkout here is InitiateCheckout.
    /function toStripe\(url\) \{\s*LEAVING = true;\s*try \{ if \(window\.sonaTrack\) \{ if \(OPTED_IN\) sonaTrack\("InitiateCheckout"\); else sonaTrack\("Lead"\); \} \}/.test(slps) &&
    /OPTED_IN = sessionStorage\.getItem\("sona\.optin\.lead"\) === "1";/.test(slps) && (slps.match(/sonaTrack\("/g) || []).length === 4 &&
    // …and back from Stripe, once the server says the plan is on, the sale: StartTrial or Purchase, once per checkout
    /if \(j\.ok && j\.activated\) told\(j\);/.test(slps) && /if \(j\.trial\) sonaTrack\("StartTrial"\); else sonaTrack\("Purchase"\);/.test(slps));
  // SLPCLEAN1 (17 Nov 2026): the dashboard lost the community, the AI
  // homework draft and the day planner; SLPPRO1 replaced the planner with
  // Session games. The page promises what it has.
  ok("the clinician offer is what the dashboard does: Sona games in session, a client login or link, home practice and homework",
    ["Pick Sona games for each session", "Share the app with clients", "See who practiced at home", "Send homework home"].every(label => flat.includes(label)) &&
    /Choose a sound and an age\. Sona picks three of its games, and you play them right on your device, set to that child[’']s sound\./.test(flat) && !/Plan session activities|Plan activities/.test(flat));
  ok("…and nothing it no longer has: no community, no AI homework draft, no tomorrow's sessions", !/community|Create AI homework|Draft homework|Plan tomorrow/i.test(flat),
    (flat.match(/.{0,40}(community|Create AI homework|Draft homework|Plan tomorrow).{0,40}/i) || [""])[0]);
  ok("…and its storage answer says what reaches the AI and what the login email holds",
    /Session games sends Anthropic, our AI provider, the sound, word position, age band and session length you choose and the few words you type about what the child loves, to pick the games, and Sona doesn't keep them; leave out children's names\. A game you play from Session games runs on your device and saves nothing to a family's Sona\./.test(flat) &&
    /Add a family emails the parent their Sona login too, so that email holds the password/.test(flat));
  // "Unlimited families" and "every game" are true only while a plan is on
  // (CLAUDE.md): each is said of a plan, and the free version keeps its one
  // phrase.
  ok("the page keeps the free version's phrase, and says 'unlimited' once, on the Sona Pro card",
    /daily practice and free games/i.test(flat) && !/free forever/i.test(flat) &&
    (flat.match(/unlimited/gi) || []).length === 1 && /Unlimited accounts for clients/.test(pro));
  const pricing = (shown.match(/<section class="wrap pricing"[\s\S]*?<\/section>/) || [""])[0];
  const outside = shown.replace(pricing, "").replace(/<[^>]+>/g, " ").replace(/\s+/g, " ");
  // The kid-side line names the plans on sale: "Sona Pro" in the markup, and
  // "Sona Pro or Sona Clinic" from the switch (SLPSITE1).
  ok("…and outside the plans, 'every game' only with the plan that brings it",
    (outside.match(/every game[^.]*/gi) || []).every((m) => /while your Sona Pro plan is on/.test(m)) &&
    /while your <span id="planNames">Sona Pro<\/span> plan is on\./.test(shown) && /\$\("planNames"\)\.textContent = "Sona Pro or Sona Clinic";/.test(slps),
    (outside.match(/every game[^.]*/gi) || []).join(" | "));
  // GoHighLevel sent it from 17 to 24 Nov 2026; since GHLEXIT1 (Travis: "I
  // want to get rid of go high level") Resend does, and the page says so.
  ok("the storage answer says Resend delivers a parent's email and Sona keeps no copy, and names no GoHighLevel",
    /we hand it to Resend to deliver that one email with the link\. Sona's own server keeps no copy: not stored, not logged\./.test(flat) &&
    !/keep it nowhere/.test(flat) && !/GoHighLevel|HighLevel/.test(flat));
  ok("the storage answer names Resend for the emails and the list",
    /emails and the email list via Resend/.test(flat) && !/sign-in emails via Resend/.test(flat));
  ok("…and Stripe for a trial's card, which Sona never sees",
    /Your card, when you start a free trial: held by Stripe, which runs the checkout and the billing\. Sona never sees the card number\./.test(flat));
  ok("the page still explains how a clinician or family can remove a child's data",
    /stop sharing[^.]*or you remove the child from your caseload/.test(flat));
  ok("the clinician page links the Terms", /href="\/terms"/.test(shown));
}

// ── the Terms the clinician plan is sold under (24 Sep 2026) ──
// Each pin is a sentence a reviewer found untrue against the code: the cap
// counts sign-ups (per code and per clinician), not families; a pilot place
// no longer brings Premium, only a Founding Families one; and nothing holds
// a clinician's own Premium to one device.
{
  const decomment = (t) => t.replace(/\{\/\*[\s\S]*?\*\/\}/g, " ").replace(/\/\*[\s\S]*?\*\//g, " ").replace(/(^|[^:"'\\])\/\/[^\n]*/g, "$1");
  const terms = decomment(readFileSync(APP + "/app/terms/page.tsx", "utf8")).replace(/\{" "\}/g, " ").replace(/\s+/g, " ");
  // 12 Nov 2026: no cap on a covered link, so the Terms say "no limit" and
  // the old "up to 300 sign-ups a year" is gone with the number.
  ok("Terms: Sona Pro at the library's price, with no limit on families while it is on",
    /<strong>\{PRO_NAME\}<\/strong> on speaksona\.com for <strong>\{PRO_PRICE\} per month<\/strong>/.test(terms) && /There is no limit on how many families join through your link while it is active\./.test(terms) &&
    !/COVERED_REDEEM_CAP|sign-ups a year|we raise it on request/.test(terms), terms.match(/A speech-language pathologist[^.]*\.[^.]*\./)?.[0]);
  ok("Terms: the free trial's terms — the first time, a card, no charge that day, charged when it ends unless cancelled, never if cancelled during it, once per clinician",
    /The first time you start monthly \{PRO_NAME\}, the first \{PRO_TRIAL_DAYS\} days are free\. You enter a card at checkout and are not charged that day\. Unless you cancel before the trial ends, your card is charged \{PRO_PRICE\} when it ends and then each month until you cancel\. If you cancel during the trial, you are never charged\. One free trial per clinician\./.test(terms));
  ok("Terms: Pro renews monthly and cancellation retains paid access through the paid month or trial",
    /\{PRO_NAME\} renews automatically each month until you cancel it/.test(terms) &&
    /dashboard and your families' Premium stay on until the end of the month you paid for \(or of the free trial\)/.test(terms.replace(/&apos;/g, "'")));
  // SLPPRO1 (17 Nov 2026, #302): the dashboard is part of Sona Pro, and the
  // homepage's free-dashboard signups of 13 to 17 Nov moved to the trial
  // (Travis: "Move them to the trial"), so no free-dashboard signup is
  // promised. "Join the clinician community" went with the community.
  ok("Terms: the dashboard (Session games among it) is part of Sona Pro, and no free-dashboard signup or community is promised (SLPPRO1)",
    /It includes the clinician dashboard \(Session games/.test(terms) && !/free dashboard signup|Free clinician dashboard|Free dashboard access/i.test(terms) &&
    !/community/i.test(terms), (terms.match(/.{0,60}(community|free dashboard signup).{0,40}/i) || [])[0]);
  ok("Terms: removing a child and deleting the account survive cancellation",
    /Removing a child from your dashboard, and deleting your account, keep working\./.test(terms));
  // SONA CLINIC (17 Nov 2026): one price for a practice, from lib/caseload,
  // never divided per clinician; one trial across both plans; the owner sees
  // two counts per clinician and never a child; a clinician's cover ends when
  // they leave, are removed or the plan ends; only the owner cancels.
  ok("Terms: Sona Clinic at the library's price and seats, the owner included, members joining from their own email",
    /<strong>\{CLINIC_NAME\}<\/strong> is for a practice\. The clinician who buys it on speaksona\.com \(the owner\) pays <strong>\{CLINIC_PRICE\} per month<\/strong>, and it covers up to \{CLINIC_SEATS\} clinicians at the practice, the owner included\./.test(terms) &&
    /once they accept the invitation emailed to them, gets everything \{PRO_NAME\} includes/.test(terms) &&
    // ("One free trial per clinician" is the trial's rule, not a price)
    !/\$100\b|\$99\.00|\$3\.96|per seat|(a|per) clinician (a|per) month/i.test(terms));
  ok("Terms: Sona Clinic's trial states its terms, and ONE free trial covers both plans",
    /\{CLINIC_NAME\} starts the same way: the first \{CLINIC_TRIAL_DAYS\} days are free, a card is entered at checkout and not charged that day, and unless the owner cancels before the trial ends the card is charged \{CLINIC_PRICE\} when it ends and then each month until it is canceled\./.test(terms) &&
    /The one free trial covers both plans: if you have had a \{PRO_NAME\} or \{CLINIC_NAME\} subscription before, either plan you start is charged at checkout, with no free days\./.test(terms));
  ok("Terms: what a Clinic owner sees is two counts per clinician, never a child",
    /the owner sees two numbers: how many children that clinician has on Sona, and how many of them practiced in the last 7 days\. The owner never sees a child's name, initials, age, sounds, pass rate or homework\./.test(terms.replace(/&apos;/g, "'")));
  // Since 18 Nov 2026 (SLPSITE1) the dashboard has no plan page: Manage
  // billing is in Settings, on the web.
  ok("Terms: a clinician's Clinic cover ends when they leave, are removed or the plan ends; only the owner cancels, from Settings → Manage billing",
    /when they leave, when the owner removes them, or when the plan ends\./.test(terms) && /Only the owner manages billing for \{CLINIC_NAME\} and can cancel it\./.test(terms) &&
    /\{CLINIC_NAME\} renews automatically each month in the same way until the owner cancels it there/.test(terms) &&
    /<strong>Settings &rarr; Manage billing<\/strong>/.test(terms) && !/(Your plan|Sona Pro) &rarr; Manage billing/.test(terms) &&
    /Only the practice owner who bought \{CLINIC_NAME\} can cancel it\./.test(terms));
  ok("Terms: a Clinic plan covering one practice's clinicians is not reselling, and the section names both plans",
    /nor is a \{CLINIC_NAME\} plan covering the clinicians at one practice and the families on their caseloads\./.test(terms) &&
    /<Section title="Sona Pro and Sona Clinic for clinicians">/.test(terms));
  ok("Terms: every older promise is kept — the free dashboard before 12 Nov, free forever before 24 Sep, own Premium 24–29 Sep, the yearly plans still renewing",
    /Clinicians who signed up before 12 November 2026/.test(terms) && /Clinicians who signed up before 24 September 2026/.test(terms) &&
    /Clinicians who signed up from 24 to 29 September 2026/.test(terms) && /Yearly plans sold until 12 November 2026\./.test(terms) && /were replaced by \{PRO_NAME\} and can't be bought now\. If you hold one, it keeps renewing at the price you subscribed at/.test(terms.replace(/&apos;/g, "'")));
  ok("Terms: only Founding Families places are free regardless — never 'pilot places'",
    /Founding Families places are free and unaffected by these prices\./.test(terms) && !/[Pp]ilot and founding places|pilot place/.test(terms));
  ok("Terms: the clinician's own Premium is 'your own phone or tablet', each link once — never 'one phone'",
    /Premium on your own phone or tablet/.test(terms) && /each link works once/i.test(terms) && !/one phone/i.test(terms));
  // The redeem route's words at the cap are the ones the Terms point at.
  const redeem = readFileSync(APP + "/app/api/slp/redeem/route.ts", "latin1");
  ok("…and the redeem error at the cap sends the family to their clinician, and her to Sona",
    /ask your speech therapist to contact Sona/.test(redeem) && !/ask your SLP for a fresh link/.test(redeem));
}

// ── SONA CLINIC HIDDEN: what the Terms and the privacy page say while it is off (SLPSITE1, 18 Nov 2026) ──
// The Terms keep every Clinic paragraph, each behind clinicOn() (a TSX
// branch), so the switch brings them back word for word; the privacy page is
// static, so its Clinic lines come out while the switch is off and go back
// with it (CLAUDE.md says which). Read from source: what is left once every
// clinicOn() branch is set aside is what a reader meets today.
{
  const cl = readFileSync(APP + "/lib/caseload.ts", "utf8");
  const CLINIC_ON = (cl.match(/^export const CLINIC_ON = (true|false);/m) || [])[1] === "true";
  const decomment = (t) => t.replace(/\{\/\*[\s\S]*?\*\/\}/g, " ").replace(/\/\*[\s\S]*?\*\//g, " ").replace(/(^|[^:"'\\])\/\/[^\n]*/g, "$1");
  // Set aside "clinicOn() && (…)" and the first arm of "clinicOn() ? (…)":
  // the text inside the parentheses that open right after each.
  const withoutClinic = (src) => {
    let out = "", i = 0;
    const re = /clinicOn\(\)\s*(?:&&|\?)\s*\(/g;
    let m;
    while ((m = re.exec(src))) {
      out += src.slice(i, m.index);
      let depth = 1, j = m.index + m[0].length;
      for (; j < src.length && depth > 0; j++) { if (src[j] === "(") depth++; else if (src[j] === ")") depth--; }
      i = j; re.lastIndex = j;
    }
    return out + src.slice(i);
  };
  const termsSrc = decomment(readFileSync(APP + "/app/terms/page.tsx", "utf8")).replace(/^import[\s\S]*?;$/gm, "").replace(/\s+/g, " ");
  const branches = (termsSrc.match(/clinicOn\(\)\s*(?:&&|\?)\s*\(/g) || []).length;
  ok("Terms: every Sona Clinic paragraph sits behind clinicOn(), so the switch brings it back (" + branches + " branches)",
    branches >= 3 && /<strong>\{CLINIC_NAME\}<\/strong> is for a practice\./.test(termsSrc) && !/CLINIC_ON\b/.test(termsSrc.replace(/clinicOn/g, "")));
  if (!CLINIC_ON) {
    const left = withoutClinic(termsSrc);
    // (and the setting-aside stopped where each branch did: the Sona Pro
    // terms around and after them are all still there)
    ok("Terms: with the switch off, nothing left names Sona Clinic or its price, seats or trial",
      /<Section title="Sona Pro for clinicians">/.test(left) && /<strong>Monthly free trial\.<\/strong> The first time you start monthly \{PRO_NAME\}/.test(left) &&
      /Removing a child from your dashboard, and deleting your account, keep working\./.test(left) && /Yearly plans sold until 12 November 2026\./.test(left) &&
      /<Section title="Canceling &amp; refunds">/.test(left) && /<strong>Settings &rarr; Manage billing<\/strong>/.test(left) &&
      !/CLINIC_NAME|CLINIC_PRICE|CLINIC_SEATS|CLINIC_TRIAL_DAYS|Sona Clinic|\$99(?![.\d])/.test(left), (left.match(/.{0,60}(CLINIC_[A-Z_]+|Sona Clinic|\$99(?![.\d])).{0,40}/) || [""])[0]);
    const priv = readFileSync(APP + "/public/privacy.html", "utf8").replace(/<!--[\s\S]*?-->/g, "").replace(/<script[\s\S]*?<\/script>/g, "").replace(/<style[\s\S]*?<\/style>/g, "").replace(/<[^>]+>/g, " ").replace(/\s+/g, " ");
    ok("the privacy page names no Sona Clinic while it is hidden (its lines go back with the switch)",
      !/Sona Clinic|\$99(?![.\d])|practice owner|clinic owner/i.test(priv), (priv.match(/.{0,60}(Sona Clinic|\$99(?![.\d])|practice owner|clinic owner).{0,40}/i) || [""])[0]);
  }
}

// ── ONE PHRASE FOR THE FREE VERSION (24 Sep 2026) ──
// "Daily practice and free games", on every clinician and legal surface.
// Coming-soon titles are not playable yet. Keep the promise count-free so
// parked content cannot inflate it. freemiumtest holds the family surfaces.
{
  const decomment = (t) => t.replace(/<!--[\s\S]*?-->/g, " ").replace(/\{?\/\*[\s\S]*?\*\/\}?/g, " ").replace(/(^|[^:"'\\])\/\/[^\n]*/g, "$1");
  for (const rel of ["public/for-slps.html", "public/slp.html", "public/privacy.html", "app/terms/page.tsx", "app/families/page.tsx"]) {
    const src = decomment(readFileSync(APP + "/" + rel, "utf8")).replace(/\s+/g, " ");
    ok(rel + " names the free version as 'daily practice and free games'", /daily practice (and|\+) free games/i.test(src));
    ok(rel + " never undersells it as 'two games'", !/\btwo (free )?games\b/i.test(src), (src.match(/.{0,60}\btwo (free )?games\b.{0,40}/i) || [])[0]);
  }
  // TRIAL FIRST (3 Oct 2026): speaksona.com sends parents to the iPhone app,
  // where a new family starts with the trial and has no free version, so its
  // cost answer promises none (and still never "two games")
  const home = decomment(readFileSync(APP + "/public/parents.html", "utf8")).replace(/\s+/g, " ");
  ok("public/parents.html promises no free version: a new family in the app starts with the trial", !/daily practice (and|\+) free games|free games|free version/i.test(home),
    (home.match(/.{0,60}(daily practice (and|\+) free games|free games|free version).{0,40}/i) || [])[0]);
  ok("public/parents.html never undersells it as 'two games'", !/\btwo (free )?games\b/i.test(home));
}

// ── the rulebook agrees with the code it describes (24 Sep 2026) ──
// CLAUDE.md is what the next agent obeys. It listed "pilots and founders" as
// free regardless of the switch, while premium() counts only FOUNDING pilots
// — and "Yes, share progress" makes every consenting family a pilot, so an
// agent "fixing" premium() to match the doc would hand every uncovered
// clinician's families Premium. And STRIPE_SETUP.md names the env var that
// lib/caseload.ts reads for the caseload billing page; a doc naming a
// different one is an instruction that silently does nothing.
{
  const md = readFileSync(APP + "/CLAUDE.md", "utf8").replace(/\s+/g, " ");
  const sona = readFileSync(APP + "/public/sona.js", "utf8");
  const prem = (sona.match(/function premium\(\) \{[\s\S]*?\n  \}/) || [""])[0];
  ok("CLAUDE.md: free regardless of the switch means FOUNDING pilots (ff- codes), never pilots in general",
    /founding pilots \(`ff-` codes\) and founders/.test(md) && !/; pilots and founders;/.test(md));
  ok("…and premium() agrees: founding pilots, never isPilot()", /foundingPilot\(\)/.test(prem) && !/isPilot\(\)/.test(prem), prem);
  // Founding Families places are CLOSED (Travis, 14 Nov 2026; server.md B4).
  // POST /api/founding answers 410 and reads, stores and forwards nothing (it
  // took a child's name and a parent's cell, kept them for good and sent them
  // to a CRM webhook). GET stays, so a code minted before closing still
  // verifies and every founding family keeps Premium (sona.js is untouched).
  const ffRoute = readFileSync(APP + "/app/api/founding/route.ts", "utf8").replace(/\/\*[\s\S]*?\*\/|\/\/[^\n]*/g, "");
  const ffPost = (ffRoute.match(/export async function POST\([^)]*\) \{[\s\S]*?\n\}/) || [""])[0];
  ok("Founding Families: POST /api/founding answers 410 and reads, stores and forwards nothing",
    /status: 410/.test(ffPost) && !/req\.json|req\.text|kvCmd|SET|LPUSH|fetch\(|LEAD_WEBHOOK_URL|child|cell/.test(ffPost) && !/LEAD_WEBHOOK_URL|ff:apps|"SET"/.test(ffRoute), ffPost);
  ok("…and GET still answers whether an earlier code exists (founding families keep their links)",
    /export async function GET\(/.test(ffRoute) && /\["GET", "ff:app:" \+ id\]/.test(ffRoute));
  const ffPage = readFileSync(APP + "/public/founding.html", "utf8");
  ok("…and founding.html is a short closed note: no box, no form, nothing posted, a way to /for-parents",
    /Founding Families places are closed\./.test(ffPage) && !/<input|<select|<textarea|<form|fetch\(|<script/i.test(ffPage) && /href="\/for-parents"/.test(ffPage));
  // Old open routes nothing called (server.md B5, B7; 14 Nov 2026): a free
  // AI or avatar proxy, a family's whole backup kept 48 hours, the old Friday
  // email's list, and the parked story page's AI writer, which was sent the
  // child's name. None may come back, and no page may call one.
  const GONE = ["chat", "coach", "heygen", "pair", "story", "trial", "cron/weekly"];
  ok("the deleted routes stay deleted: " + GONE.join(", "), GONE.every((r) => !existsSync(APP + "/app/api/" + r)), GONE.filter((r) => existsSync(APP + "/app/api/" + r)).join(", "));
  const callers = readdirSync(APP + "/public").filter((f) => /\.(html|js)$/.test(f))
    .filter((f) => /["'`]\/api\/(chat|coach|heygen|pair|story|trial|cron\/weekly)\b/.test(readFileSync(APP + "/public/" + f, "utf8")));
  ok("…and no page or script calls one", callers.length === 0, callers.join(", "));
  const crons = (JSON.parse(readFileSync(APP + "/vercel.json", "utf8")).crons || []).map((c) => c.path);
  ok("…and the only daily job is /api/cron/nurture (the Friday email is off)", JSON.stringify(crons) === JSON.stringify(["/api/cron/nurture"]), crons.join(", "));
  ok("…and story.html asks no server for a story (it was sent the child's name)", !/fetch\(\s*["']\/api\/story/.test(readFileSync(APP + "/public/story.html", "utf8")));
  ok("…and sona.js mirrors no trial to a server", !/mirrorTrial|fetch\("\/api\/trial"/.test(sona));
  ok("…and sona.js still honours a founding family: foundingPilot(), the verified ?ff= check, and NO_IMPORT",
    /function foundingPilot\(\)/.test(sona) && /fetch\("\/api\/founding\?id="/.test(sona) && /const NO_IMPORT = \[[^\]]*"sona\.founding\.v1"/.test(sona));
  const setup = readFileSync(APP + "/STRIPE_SETUP.md", "utf8");
  const cl = readFileSync(APP + "/lib/caseload.ts", "utf8");
  ok("STRIPE_SETUP.md names the caseload portal env var lib/caseload.ts reads, and says the configuration cancels at period end",
    /STRIPE_PORTAL_CONFIG_CASELOAD/.test(setup) && /process\.env\.STRIPE_PORTAL_CONFIG_CASELOAD/.test(cl) &&
    /created|creates/.test(setup) && /mode: "at_period_end"/.test(cl));
}

// ── Rachel's credentials, everywhere she is presented as an SLP (29 Sep 2026) ──
// Travis: "make sure that it says everywhere that you're talking about her
// being a SLP … that she's a CF. So like MS, CF-SLP." She holds an Idaho CF
// licence and a master's and is in her fellowship year, so "Rachel, MS,
// CF-SLP" is exactly true. Wherever her name is followed by a description of
// her as a clinician ("Rachel — licensed…", "Rachel, a licensed…", "Rachel
// Wardrop, MS ·", "Rachel (pediatric SLP)"), it must be that post-nominal.
// And no page or app surface may claim more: no CCC, no "certified".
// Since the follow-up the same day, the anonymous line is gone too: copy that
// presents Sona's own SLP without her name ("Built with a licensed SLP", "our
// SLP", "reviewed by a pediatric SLP") names her instead, and a page that
// pairs Rachel with "SLP" or "speech-language pathologist" in one sentence
// carries "MS, CF-SLP" somewhere on it. A child's OWN therapist ("your SLP",
// "your child's speech-language pathologist") is someone else, and is not
// matched.
{
  const files = ["public/manifest.webmanifest"];
  for (const f of readdirSync(APP + "/public")) if (f.endsWith(".html")) files.push("public/" + f);
  const walk = (d) => { for (const e of readdirSync(APP + "/" + d, { withFileTypes: true })) {
    if (e.isDirectory()) walk(d + "/" + e.name); else if (/\.tsx?$/.test(e.name)) files.push(d + "/" + e.name); } };
  walk("app"); walk("lib");
  const visible = (f) => readFileSync(APP + "/" + f, "utf8")
    .replace(/<!--[\s\S]*?-->/g, " ").replace(/\/\*[\s\S]*?\*\//g, " ").replace(/^\s*\/\/.*$/gm, " ");
  const bare = [], claims = [], anon = [], unpaired = [];
  // ONE named exception (Travis, 9 Oct 2026, of the ads' bridge page /try:
  // "take out MS, CF-SLP, just leave in a pediatric speech language pathologist
  // in her clinical fellowship"). Only that exact line on that page; the
  // fellowship is still said, so it stays true.
  const BRIDGE = "Built with Rachel, a pediatric speech-language pathologist in her clinical fellowship.";
  for (const f of files) {
    let t = visible(f);
    if (f === "public/try.html") t = t.split(BRIDGE).join(" ");
    for (const m of t.match(/Rachel(?: Wardrop)?(?!, MS, CF-SLP)[^<.\n]{0,6}(?:[Ll]icensed|[Pp]ediatric|speech-language|SLP|MS\b)/g) || []) bare.push(f + ": " + m);
    for (const m of t.match(/\bCCC\b|board.certified|ASHA.certified|\bcertified\b|fully licen[sc]ed/gi) || []) claims.push(f + ": " + m);
    for (const m of t.match(/\b(?:built|made|designed|shaped|reviewed|created|developed)\s+(?:with|by)\s+(?:a|an|our)\s+(?:licensed\s+)?(?:pediatric\s+)?(?:SLP|speech-language pathologist)\b|\bour SLP\b/gi) || []) anon.push(f + ": " + m);
    if (/Rachel[^<>.]{0,160}?(?:speech-language pathologist|\bSLP\b)|(?:speech-language pathologist|\bSLP\b)[^<>.]{0,160}?Rachel/.test(t) && !/MS, CF-SLP/.test(t)) unpaired.push(f);
  }
  ok("every place Rachel is named as a clinician says 'Rachel, MS, CF-SLP'", bare.length === 0, bare.join(" | "));
  ok("…and no page or app surface claims a certification she does not hold", claims.length === 0, claims.join(" | "));
  ok("…and no line presents Sona's own SLP without naming her ('Built with a licensed SLP', 'our SLP')", anon.length === 0, anon.join(" | "));
  ok("…and every page that calls Rachel an SLP carries 'MS, CF-SLP'", unpaired.length === 0, unpaired.join(", "));
  // Progress left this list on 5 Nov 2026: it no longer names Rachel at all
  // (Travis: "take out built with Rachel on the progress sheet").
  const carry = ["parents", "subscribe", "trial", "talk", "slp"]
    .filter((n) => !/Rachel(?: Wardrop)?, MS, CF-SLP/.test(visible("public/" + n + ".html")));
  ok("…and the pages that introduce her all carry it", carry.length === 0, carry.join(", "));
  // The line changed on 1 Oct 2026 (Travis): she is described as "a pediatric
  // speech-language pathologist in her clinical fellowship" everywhere, so the
  // earlier "licensed pediatric speech-language pathologist" line is gone
  // from every surface (a child's own SLP, "a licensed speech-language
  // pathologist", is someone else and is not matched).
  const oldLine = files.filter((f) => /licensed pediatric speech-language pathologist/i.test(visible(f)));
  ok("…and every surface uses the new line: no 'licensed pediatric speech-language pathologist' left", oldLine.length === 0, oldLine.join(", "));
}

console.log(fails ? fails + " FAILURES" : "ALL GREEN");
process.exit(fails ? 1 : 0);
