// The practice plan: a parent's note becomes the words the games ask for.
// Runs the bundled rules in memory, as NativeFamilyRules does. No network.
//   node tests/goal-plan.mjs
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';
import assert from 'node:assert/strict';

const rules = resolve(dirname(fileURLToPath(import.meta.url)), '../modules/SonaFamilyRules/Sources/SonaFamilyRules/Rules');
const files = ['host', 'sona', 'gamecontent', 'story-game-copy', 'goal-plan', 'charge-selection',
    'say-game-selection', 'book-word-selection', 'feed-selection', 'arcade-checkpoint-selection'];
const sources = Object.fromEntries(files.map(name => [name, readFileSync(resolve(rules, name + '.js'), 'utf8')
    .replace('try { _reportTouch(); } catch (e) {}', '')]));

// The rules load once. Every call gets a copy of one phone's storage, and like
// the app only the changes are kept.
const context = vm.createContext({});
const install = storage => context.nativeInstall(JSON.stringify({ storage, access: { premium: true }, canSell: true }));
vm.runInContext(sources.host, context);
install({});
for (const name of files.slice(1)) vm.runInContext(sources[name], context);
function phone(profile = {}, more = {}) {
    const storage = { 'sona.profile.v1': JSON.stringify({ childName: 'Milo', childAge: '7', focusSounds: ['S'], onboarded: true, ...profile }), ...more };
    return {
        storage,
        run(operation, input = {}, look = null) {
            install(storage);
            if (look) return look(context);
            const out = JSON.parse(context.nativeRun(JSON.stringify({ operation, input })));
            Object.assign(storage, out.changed);
            out.removed.forEach(key => delete storage[key]);
            return out.result;
        },
        profile() { return JSON.parse(storage['sona.profile.v1']); }
    };
}
// The day the way sona.js writes it, so a round count is today's.
const today = p => p.run('', {}, c => vm.runInContext('Sona.rotAdvance(), JSON.parse(localStorage.getItem("sona.today.v1")).d', c));
let checks = 0;
const ok = (name, fn) => { fn(); checks++; };

// ── reading a note with no network ──
const notes = [
    ["She's working on R at the end of words, like car and star.", 'R', 'f', ['car', 'star']],
    ['My son struggles with his S sound at the beginning of words', 'S', 'i', []],
    ['L blends like clock, flag and plane', 'L', 'b', ['clock', 'flag', 'plane']],
    ['he says w for r', 'R', null, []],
    ['She says "th" for "s". Words: sun, soap, sock', 'S', null, ['sun', 'soap', 'sock']],
    ['Working on K. His teacher said practice cake and cookies for a week', 'K', null, ['cake', 'cookie']],
    ['t instead of k', 'K', null, []],
    ['final /k/: book, duck, truck', 'K', 'f', ['book', 'duck', 'truck']],
    ['vocalic R please', 'R', 'v', []],
    ['rrrr', 'R', null, []],
    ['sh in the middle', 'SH', 'm', []],
    ['voiced th', 'THV', null, []],
    ['th at the start and end', 'TH', null, []],
    ["the rabbit, rocket and robot are hard for him", 'R', 'i', ['rabbit', 'rocket', 'robot']],
];
for (const [note, sound, pos, words] of notes) ok(note, () => {
    const plan = phone().run('goalDraft', { note });
    assert.ok(plan.found, note);
    assert.equal(plan.sound, sound, note);
    if (pos) assert.equal(plan.pos, pos, note);
    for (const word of words) assert.ok(plan.words.includes(word), `${note}: no ${word} in ${plan.words}`);
    assert.ok(plan.words.length >= Math.min(4, plan.choices.length) && plan.words.length <= 8, note);
    const bank = plan.choices.map(c => c.word);
    assert.ok(plan.words.every(word => bank.includes(word)), note);
    assert.ok(plan.choices.every(c => c.emoji), note);
});
for (const note of ['', 'hello', "I don't know what he needs", 'He is 5 and loves trucks and dinosaurs?'])
    ok('no guess: ' + note, () => assert.equal(phone({ focusSounds: [] }).run('goalDraft', { note }).found, false, note));
ok('a word Sona does not have is named, never asked', () => {
    const plan = phone().run('goalDraft', { note: 'R words like rabbit, raccoon and rooster' });
    assert.deepEqual(plan.missing, ['raccoon', 'rooster']);
    assert.ok(!plan.words.includes('raccoon') && plan.words.includes('rabbit'));
});
ok("the child's name never leaves the phone", () => {
    const kids = { 'sona.kids.v1': JSON.stringify({ list: [{ slot: '' }, { slot: 'k2' }], active: '', hi: 2 }),
        'sona.profile.v1@k2': JSON.stringify({ childName: 'Ana Rae' }) };
    const { note } = phone({}, kids).run('goalNote', { note: "Milo's R. MILO and Ana and rae say banana" });
    assert.equal(note, "my child's R. my child and my child and my child say banana");
});

// ── the online reader's answer is checked like anything from outside ──
ok('an answer from outside', () => {
    const p = phone();
    const plan = p.run('goalDraft', { note: 'like car', sound: 'R', pos: 'f', words: ['star', 'poop', 'rabbit', 'star'] });
    assert.deepEqual(plan.words.slice(0, 2), ['star', 'car']);
    assert.ok(!plan.words.includes('poop') && !plan.words.includes('rabbit'));
    assert.equal(p.run('goalDraft', { note: 'S please', sound: 'QQ', pos: 'z', words: ['x'] }).sound, 'S');
});

// ── every sound, place and age makes a plan that can be saved and played ──
for (const age of ['3', '7']) for (const sound of ['P', 'B', 'M', 'N', 'T', 'D', 'K', 'G', 'F', 'V', 'S', 'Z', 'SH', 'CH', 'J', 'L', 'R', 'TH', 'THV'])
    for (const pos of ['i', 'm', 'f', 'v', 'b', 'mix']) ok(`${age} ${sound} ${pos}`, () => {
        const p = phone({ childAge: age });
        const plan = p.run('goalPlace', { sound, pos });
        assert.ok(plan.words.length, `${age} ${sound} ${pos}`);
        const kept = p.run('goalSave', plan);
        assert.deepEqual([kept.sound, kept.pos, kept.words], [sound, plan.pos, plan.words]);
        const summary = p.run('summary');
        assert.equal(summary.sound, sound);
        assert.deepEqual(summary.goalWords, plan.words);
        if (age === '3') assert.ok(!['v', 'b'].includes(plan.pos) && !(sound === 'R' && plan.pos === 'f'), 'held for ages 2 to 4');
        // Five rounds in all six games.
        const asked = [];
        for (let n = 0; n < 5; n++) {
            p.storage['sona.today.v1'] = JSON.stringify({ d: today(p), n });
            for (const game of ['glide', 'run', 'tiles', 'slice', 'rise', 'dino']) {
                const round = p.run('practiceTarget', { game: `arcade-${game}.html` });
                assert.equal(round.sound, sound);
                for (const item of [round.target, round.easier]) if (item) {
                    assert.equal(item.pieces.map(piece => piece.text).join(''), item.level !== 'isolation' && item.display || item.t);
                    assert.ok(item.pieces.some(piece => piece.marked));
                }
                assert.equal(round.selectedRung, ['isolation', 'syllable', 'word', 'sentence'].indexOf(round.target.level));
                if (round.easier) assert.ok(['isolation', 'syllable'].includes(round.easier.level) || round.target.level === 'sentence');
                if (game === 'glide') asked.push(round.target);
                else if (n % 2) assert.equal(round.target.t, asked[n].t);
                const live = p.run('arcadeCheckpoint', { game, card: 0, sound, boostLevel: round.target.level, boostAsk: round.target.t });
                assert.equal(live.bare.level, 'isolation', 'during play it is still the quick sound');
            }
        }
        assert.equal(asked[0].level, 'isolation', 'the sound alone comes first');
        for (const n of [1, 3]) { assert.equal(asked[n].level, 'word'); assert.ok(plan.words.includes(asked[n].word)); }
        if (plan.words.length > 1) assert.notEqual(asked[1].word, asked[3].word, 'the words take turns');
    });

const saveR = (p, words = ['car', 'star']) => p.run('goalSave', { sound: 'R', pos: 'f', words });
ok('once the sound is earned, a word may open the day', () => {
    const p = phone(); saveR(p);
    p.run('rungWin', { sound: 'R', rung: 0, pos: 'f' }); p.run('rungWin', { sound: 'R', rung: 0, pos: 'f' });
    assert.ok(['car', 'star'].includes(p.run('practiceTarget').target.word));
});
ok("only the practice sound's letters are orange", () => {
    const orange = item => item.pieces.filter(piece => piece.marked).map(piece => piece.text).join('');
    for (const [sound, pos, word, letters] of [['R', 'f', 'car', ['r', 'ar']], ['S', 'f', 'bus', ['s']], ['R', 'b', 'tree', ['r', 'tr']]]) {
        const p = phone();
        p.run('goalSave', { sound, pos, words: [word] });
        const first = p.run('practiceTarget', { game: 'arcade-glide.html' }).target;
        assert.equal(orange(first), first.t, 'a bare sound is orange whole');
        p.storage['sona.today.v1'] = JSON.stringify({ d: today(p), n: 1 });
        const round = p.run('practiceTarget', { game: 'arcade-glide.html' });
        assert.equal(round.target.word, word);
        assert.ok(letters.includes(orange(round.target)), `${word}: ${orange(round.target)}`);
    }
});
ok('a phone that cannot check a word is only ever asked the sound', () => {
    const p = phone(); saveR(p);
    p.run('rungWin', { sound: 'R', rung: 0, pos: 'f' }); p.run('rungWin', { sound: 'R', rung: 0, pos: 'f' });
    assert.equal(p.run('practiceTarget', { wordCheck: true }).target.level, 'word');
    assert.equal(p.run('practiceTarget', { wordCheck: false }).target.level, 'isolation');
});
ok('a word said well never skips the steps in between', () => {
    const p = phone();
    p.run('goalSave', { sound: 'R', pos: 'i', words: ['rabbit'] });
    for (let i = 0; i < 4; i++) p.run('rungWin', { sound: 'R', rung: 2, pos: 'i' });
    assert.equal(p.run('practiceTarget').masteredRung, 0);
    for (let i = 0; i < 2; i++) p.run('rungWin', { sound: 'R', rung: 0, pos: 'i' });
    assert.equal(p.run('practiceTarget').masteredRung, 1);
    for (let i = 0; i < 2; i++) p.run('rungWin', { sound: 'R', rung: 1, pos: 'i' });
    for (let i = 0; i < 2; i++) p.run('rungWin', { sound: 'R', rung: 2, pos: 'i' });
    assert.equal(p.run('practiceTarget').masteredRung, 3);
});
ok('nothing bad is saved', () => {
    const p = phone(), before = p.storage['sona.profile.v1'];
    for (const bad of [{ sound: 'R', pos: 'f', words: [] }, { sound: 'R', pos: 'f', words: ['rabbit'] }, { sound: 'R', pos: 'zz', words: ['car'] },
        { sound: 'Q', pos: 'i', words: ['car'] }, { sound: 'R', pos: 'f' }, { sound: 'R', pos: 'f', words: ['car', 'car'] }])
        assert.throws(() => p.run('goalSave', bad));
    assert.equal(p.storage['sona.profile.v1'], before);
});
ok("a speech therapist's homework wins, and the plan comes back after it", () => {
    const p = phone(); saveR(p);
    p.storage['sona.homework.v1'] = JSON.stringify({ hw: { id: 'h', sounds: ['L'], pos: 'i', words: ['lion'], due: '2999-01-01' } });
    assert.deepEqual(p.run('summary').goalWords, []);
    assert.equal(p.run('goalPlan').homework, true);
    assert.throws(() => saveR(p));
    p.storage['sona.homework.v1'] = JSON.stringify({ hw: { id: 'h', sounds: ['L'], pos: 'i', words: ['lion'], due: '2000-01-01' } });
    assert.deepEqual(p.run('summary').goalWords, ['car', 'star']);
});
ok('the sounds already picked stay, and Settings can still change things', () => {
    const p = phone({ focusSounds: ['S', 'L'], interests: ['music'] }); saveR(p);
    assert.deepEqual(p.profile().focusSounds, ['S', 'L', 'R']);
    assert.deepEqual(p.profile().interests, ['music']);
    p.run('targetSound', { sound: 'S' });
    assert.deepEqual(p.run('summary').goalWords, []);
    p.run('targetSound', { sound: 'R' });
    assert.deepEqual(p.run('summary').goalWords, ['car', 'star']);
    p.run('savePreferences', { name: 'Milo', age: '8', pos: 'f', start: '' });
    assert.deepEqual(p.run('summary').goalWords, ['car', 'star']);
    p.run('savePreferences', { name: 'Milo', age: '8', pos: 'i', start: '' });
    assert.deepEqual(p.run('summary').goalWords, []);
});
ok('removing the words keeps the sound and the place', () => {
    const p = phone(); saveR(p);
    assert.equal(p.run('goalClear').found, false);
    assert.equal(p.profile().wordPosition, 'f');
    assert.equal(p.run('summary').sound, 'R');
});
ok('a brother or sister has their own plan', () => {
    const p = phone(); saveR(p);
    p.storage['sona.kids.v1'] = JSON.stringify({ list: [{ slot: '' }, { slot: 'k2' }], active: 'k2', hi: 2 });
    p.storage['sona.profile.v1@k2'] = JSON.stringify({ childAge: '6', focusSounds: ['R'], onboarded: true });
    assert.deepEqual(p.run('summary').goalWords, []);
});
ok('saving a plan touches only the profile', () => {
    const p = phone(), keys = Object.keys(p.storage); saveR(p);
    assert.deepEqual(Object.keys(p.storage), keys);
});
ok('looking changes nothing', () => {
    const p = phone(); saveR(p);
    const before = JSON.stringify(p.storage);
    p.run('goalPlan'); p.run('goalDraft', { note: 'S words' }); p.run('goalPlace', { sound: 'L', pos: 'f' }); p.run('goalNote', { note: 'x' });
    assert.equal(JSON.stringify(p.storage), before);
});
console.log(`PASS   practice plan, ${checks} checks`);
