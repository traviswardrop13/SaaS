// Run with node tests/position-books.cjs [native/family-ios directory].
const assert = require("node:assert/strict");
const { readFileSync } = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const root = path.resolve(process.argv[2] || path.join(__dirname, ".."));
const read = file => readFileSync(path.join(root, file), "utf8");
const catalog = name => JSON.parse(read("SonaNativePreview/Content/" + name + ".json"));
function reader(age, homework = null, profile = {}) {
    const context = vm.createContext({});
    const load = name => vm.runInContext(read("modules/SonaFamilyRules/Sources/SonaFamilyRules/Rules/" + name + ".js"), context);
    load("host");
    context.nativeInstall(JSON.stringify({ storage: {
        "sona.profile.v1": JSON.stringify({ onboarded: true, childAge: String(age), focusSounds: ["S"], ...profile }),
        ...(homework && { "sona.homework.v1": JSON.stringify({ hw: homework }) })
    }}));
    load("sona");
    load("book-word-selection");
    return (input, operation = "bookWord") => {
        const { result, changed, removed } = JSON.parse(context.nativeRun(JSON.stringify({ operation, input })));
        assert.deepEqual(changed, {});
        assert.deepEqual(removed, []);
        return result;
    };
}
const select = reader(8);
const sample = { word: "messy", caption: "A messy pie!", sound: "S", pos: "m" };
assert.equal(select(sample).position, "m", "Book reader must carry the actual word position into the speech turn");
assert.equal(select(sample, "storyWord").position, "");
assert.equal(select({ ...sample, pos: "unknown" }).position, "");
assert.equal(reader(3)(sample).word, null);
// The younger reader should get the same two turns as an older reader, but
// only on pages matching this child's current assignment.
const assigned = { id: "practice", sounds: ["L", "s"], pos: "m" };
for (const [age, pos, word] of [[3, "i", "soup"], [4, "m", "messy"], [3, "f", "face"]]) {
    const page = { sound: "S", pos, word, caption: "Look at " + word + "." };
    assert.deepEqual(reader(age, { ...assigned, pos })(page), select(page), pos);
}
for (const pos of ["", "mix"]) {
    assert.equal(reader(4, { ...assigned, pos })(sample).word, "messy");
}
for (const patch of [
    { sounds: ["SH"] }, { sounds: [], repsPerDay: 10 }, { pos: "i" },
    { start: "2999-01-01" }, { due: "2000-01-01" }, { words: ["missing"] }, { words: [null] }
]) {
    assert.deepEqual(reader(4, { ...assigned, ...patch })(sample), reader(4)(sample));
}
assert.equal(reader(4, { ...assigned, words: ["Messy"] })(sample).word, "messy");
assert.equal(reader(4, { ...assigned, words: [] })(sample).word, "messy");
assert.equal(reader(4, assigned, { slpShare: false })(sample).word, null);
assert.equal(reader(4, assigned)({ ...sample, word: null }).word, null);
assert.equal(reader(4, assigned)({ ...sample, pos: undefined }).word, null);
// The shelf sets anyAge, so it asks with or without homework.
assert.equal(reader(3)({ ...sample, anyAge: true }).word, "messy");
assert.equal(reader(4)(sample, "storyWord").word, "messy");
assert.equal(reader(5)(sample).word, "messy");
const all = catalog("Books").books;
const originals = new Map(all.map(b => [b.id, b]));
const titles = new Set(all.map(b => b.title.toLowerCase()));
const ids = new Set(originals.keys());
const supplement = catalog("PositionBooks");
assert.equal(supplement.version, 1);
assert(!supplement.initialIDs.includes("painted-theo"), "mixed practice stays under All");
const counts = {};
const increment = (sound, pos) => counts[sound + pos] = (counts[sound + pos] || 0) + 1;
for (const id of new Set(supplement.initialIDs)) {
    const b = originals.get(id);
    assert(b, id);
    if (!b.season && !b.opens) increment(b.sound, "i");
}
// Each row lists the intended pronunciation group and the letters to emphasize.
// This independent fixture also covers spellings like ocean, giant, face and enough.
const practice = JSON.parse(read("tests/Fixtures/position-words.json"));
const sources = new Set();
const covers = new Set(all.map(b => b.cover));
let pageCount = 0;
for (const book of supplement.books) {
    const { id, title, sound, position: pos, pages, source, coverPage } = book;
    assert(["i","m","f"].includes(pos) && !ids.has(id) && !titles.has(title.toLowerCase()), id);
    ids.add(id);
    titles.add(title.toLowerCase());
    const art = originals.get(source);
    assert(art && !art.season && !art.opens && art.sound !== sound, id);
    assert(!sources.has(sound + "/" + source), id);
    sources.add(sound + "/" + source);
    assert.equal(pages.length, 8, title);
    assert.equal(new Set(pages.map(p => p.scene)).size, 8, title);
    assert(new Set(pages.map(p => p.key)).size >= 3, title);
    assert(pages.some(p => p.scene === coverPage), title);
    const cover = art.pages[coverPage-1].art;
    assert(!covers.has(cover), cover);
    covers.add(cover);
    increment(sound, pos);
    const assignedReader = reader(3, { sounds: [sound], pos });
    for (const { scene, key: word, text: caption } of pages) {
        const label = [title, scene, word].join(" / ");
        const picture = art.pages[scene - 1];
        assert((picture?.alt || supplement.descriptions[source]?.[scene-1]) && !picture.crop, label);
        const bytes = readFileSync(path.join(root, picture.art.replace("/assets/", "Artwork/")));
        assert.equal(bytes.subarray(8,12).toString(), "WEBP", label);
        assert(/^[a-z]+$/.test(word), label);
        const input = { title, sound, pos, word, caption, captions: pages.map(p => p.text) };
        const output = select(input);
        assert.deepEqual(assignedReader(input), output, label);
        assert.equal(output.position, pos, label);
        assert.equal(output.word?.toLowerCase(), word, label);
        assert.equal(output.sayings, 2, label);
        const { captionPieces, promptPieces } = output;
        assert.equal(captionPieces.map(p => p.text).join(""), caption, label);
        assert.equal(captionPieces.filter(p => p.key).map(p => p.text).join("").toLowerCase().replace(/[^a-z]/g, ""), word, label);
        assert.equal(promptPieces.map(p => p.text).join(""), output.word, label);
        const spelling = promptPieces.map(p => p.marked ? p.text.toUpperCase() : p.text.toLowerCase()).join("");
        assert(practice[sound + pos].split(" ").includes(spelling), label + " highlighted as " + spelling);
        pageCount++;
    }
}
const sounds = "P B M N T D K G F V S Z SH CH J L R TH THV".split(" ");
for (const s of sounds) for (const pos of "imf") assert(counts[s+pos] >= 2, s+pos);
assert.equal(Object.keys(counts).length, sounds.length * 3);
console.log("Verified", supplement.books.length, "books,", pageCount, "practice prompts and illustrations,", sounds.length * 3, "year-round groups.");
