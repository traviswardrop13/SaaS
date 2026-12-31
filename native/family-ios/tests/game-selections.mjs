// Exercise the bundled JS rules entirely in memory, like NativeFamilyRules.
// Run standalone with node tests/game-selections.mjs or via voice-checks.py.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';
import assert from 'node:assert/strict';

const project = resolve(process.argv[2] || resolve(dirname(fileURLToPath(import.meta.url)), '..'));
const rules = resolve(project, 'modules/SonaFamilyRules/Sources/SonaFamilyRules/Rules');
const context = vm.createContext({});
function evaluate(source) { return vm.runInContext(source, context); }
function load(name) {
    const source = readFileSync(resolve(rules, name + '.js'), 'utf8');
    evaluate(name === 'sona' ? source.replace('try { _reportTouch(); } catch (e) {}', '') : source);
}
load('host');
context.nativeInstall(JSON.stringify({ storage: {}, access: { premium: true }, canSell: true }));
for (const name of ['sona', 'gamecontent', 'story-game-copy', 'charge-selection',
    'say-game-selection', 'book-word-selection', 'feed-selection', 'arcade-checkpoint-selection']) load(name);

const S = context.Sona;
const guided = ['slice', 'tiles', 'glide', 'run', 'rise', 'stack'];
// These also support continuous sound practice, without a second or third checkpoint.
const liveOnly = ['dino', 'bubbles', 'feed', 'soccer', 'hoops', 'train'];
const wordGames = [...evaluate('Object.keys(nativeSayGameConfig)'), ...S.STORY_DAYS.map(day => day.game)];
const games = [...guided, 'feed', ...wordGames];
assert.equal(games.length, new Set(games).size);
function read(operation, input = {}) {
    return JSON.parse(context.nativeRun(JSON.stringify({ operation, input }))).result;
}
function seed() {
    evaluate('Math.random=(()=>{let s=170014;return ()=>((s=Math.imul(s,1664525)+1013904223)>>>0)/4294967296})()');
}
function* profiles() {
    for (const age of ['3', '7']) {
        for (const sound of S.ALL_SOUNDS) {
            for (const position of S.FAMILY_POSITIONS) {
                S.saveProfile({ focusSounds: [sound], targetSound: sound, childAge: age, wordPosition: position });
                yield { age, sound, position, expected: S.soundPos(sound) };
            }
        }
    }
}

// Every page of every shipped book asks for its own word, two times, at any
// age (Travis, 30 and 31 Dec 2026). A creation keeps the age gate and may
// have a page with no word; the talking-story policy is intact.
const { books } = JSON.parse(readFileSync(resolve(project, 'SonaNativePreview/Content/Books.json'), 'utf8'));
let requests = 0;
for (const childAge of ['3', '9']) {
    S.saveProfile({ childAge });
    for (const { title, sound, pages } of books) {
        const captions = pages.map(p => p.text);
        for (const { text: caption, key: word } of pages) {
            assert.ok(word, `${title} has a page with no word: ${caption}`);
            const selected = read('bookWord', { title, sound, caption, captions, word, anyAge: true });
            assert.equal(selected.word?.toLowerCase(), word.toLowerCase(), title);
            assert.equal(selected.sayings, 2, title);
            assert.equal(selected.promptPieces.map(p => p.text).join(''), selected.word, title);
            assert.ok(selected.captionPieces.some(p => p.key), `${title}: ${word} is not in "${caption}"`);
            requests++;
        }
    }
}
const rocket = { sound: 'R', word: 'rocket', caption: 'The rocket is stuck in mud.' };
assert.equal(read('bookWord', { ...rocket, word: null }).word, null);
assert.equal(read('storyWord', rocket).sayings, S.STORY_SAY_TIMES);
S.saveProfile({ childAge: '3' });
assert.equal(read('bookWord', rocket).word, null);
console.log(`PASS   ${books.length} books, ${requests} page requests (every page, ages 3 and 9), age gate and story counts`);

let selections = 0, prompts = 0, checkpoints = 0;
const fixture = { gates: [], feed: null };
seed();
for (const { age, sound, position, expected } of profiles()) {
    const capture = sound === 'R' && position === 'i';
    for (const game of wordGames) {
        const round = read('speechGame', { game });
        selections++;
        assert.equal(round.sound, sound, game);
        assert.ok(round.targets.length && [1, 2, 3].includes(round.sayings), game);
        assert.ok((round.intro?.length || 0) <= 200, game);
        for (const target of round.targets) {
            prompts++;
            assert.ok(target.word && target.word.length <= 100 && target.emoji, game);
            assert.ok(target.promptPieces.some(piece => piece.marked || piece.emphasis || piece.highlight), game);
            if (expected !== 'mix') assert.equal(target.position, expected, game);
            assert.equal(S.hearVerdict(target.word, sound, target.word, { level: 'word', pos: target.position }), 'pass', game);
        }
        if (capture) fixture.gates.push({ game, age, ...round });
    }
    const feed = read('feedGame');
    selections++;
    assert.equal(feed.sound, sound);
    if (capture && !fixture.feed) fixture.feed = feed;
    for (const game of [...guided, ...liveOnly]) {
        const round = read('practiceTarget', { game: 'arcade-' + game + '.html' });
        selections++;
        assert.equal(round.sound, sound);
        assert.equal(round.practicePosition, expected);
        assert.ok(round.target.t && round.requiredReps === 5, game);
        assert.equal(round.gameTitle, S.gameAct(game).name, game);
        const info = read('arcadeLevelInfo', { game });
        assert.equal(info.key, game);
        assert.ok(info.pick >= 1 && info.pick <= 3, game);
        if (liveOnly.includes(game)) {
            for (const card of [1, 2]) assert.equal(read('arcadeCheckpoint', { game, card, sound }), null, game);
        }
        for (const card of liveOnly.includes(game) ? [0] : [0, 1, 2]) {
            const check = read('arcadeCheckpoint', { game, card, sound, boostLevel: round.target.level,
                boostAsk: round.target.t, boostPosition: round.practicePosition });
            checkpoints++;
            assert.equal(check.sound, sound);
            assert.equal(check.gameID, game);
            assert.ok(check.bare.text && check.desired.text);
            if (card === 0) {
                assert.equal(check.bare.clip, '/coach/say-echo/' + sound + '-sound.wav', game);
                assert.equal(check.desired.rung, 0, game);
            }
        }
    }
}
console.log(`PASS   ${games.length} games, ${selections} selections, ${prompts} word prompts, ${checkpoints} checkpoints`);
if (process.argv[3]) writeFileSync(process.argv[3], JSON.stringify(fixture));

seed();
let ambiguous = 0, duplicate = 0, turns = 0, first;
for (let i = 0; i < 15; ++i) {
    for (const { sound, expected } of profiles()) {
        const feed = read('feedGame');
        assert.equal(feed.sound, sound);
        assert.equal(feed.turns.length, 5);
        for (const { target, choices } of feed.turns) {
            turns++;
            if (expected !== 'mix') assert.equal(target.position, expected);
            assert.equal(choices.length, 4);
            assert.equal(choices.filter(c => c.word === target.word).length, 1);
            assert.equal(new Set(choices.map(c => c.word)).size, 4);
            for (const other of choices.filter(c => c.word !== target.word)) {
                assert.ok(!S.hasSound(other.word, sound));
                assert.ok(!S.WORDS[sound].some(w => w.w === other.word));
            }
            if (new Set(choices.map(c => c.emoji)).size !== 4) duplicate++;
            if (choices.filter(c => c.emoji === target.emoji).length > 1) {
                ambiguous++;
                first ??= choices.map(c => c.word + c.emoji).join(' ');
            }
        }
    }
}
console.log(`${duplicate ? 'FAIL' : 'PASS'}   Feed Echo, ${turns} turns, ${duplicate} duplicate pictures, ${ambiguous} duplicate targets`, first || '');
if (duplicate) process.exitCode = 1;
