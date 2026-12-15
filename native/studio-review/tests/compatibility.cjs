// Re-read the frozen review data with today's Studio parser and player.
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { readdirSync } = require('node:fs');
const path = require('node:path');
const root = path.resolve(process.argv[2] || path.join(__dirname, '../../..'), 'public');
const compiler = require(path.join(root, 'studio-original.js'));
const engine = require(path.join(root, 'studio-script.js'));
const catalog = require(path.join(root, 'studio-catalog.json'));
const pairs = require('../TrialApp/Content/TrialPairs.json');
const earlier = require('../TrialApp/Content/StudioShowcase.json');
const retry = path.join(__dirname, '../fixtures/retry');

function check({ id, brief, manuscript }) {
  const activity = compiler.compile(brief, manuscript, catalog, randomUUID());
  assert(activity && compiler.read(activity, catalog), 'Invalid review project ' + id);
  for (const scene of activity.steps.concat(activity.fork?.alternate || [])) {
    if (brief.kind === 'book') assert(engine.start(scene.script, true), id);
    else assert.equal(engine.playability(scene.script).status, 'clear', id);
  }
}
assert.equal(pairs.length, 50);
assert.equal(earlier.length, 50);
for (const [i, { entry }] of pairs.entries()) {
  const other = earlier[i];
  assert.equal(entry.id, other.id);
  assert.deepEqual(entry.brief, other.brief);
  assert.notDeepEqual(entry.manuscript, other.manuscript);
  check(entry);
  check(other);
}

const files = readdirSync(retry).filter(name => name.endsWith('.json')).sort();
assert.deepEqual(files, ['04', '10', '14', '16', '17', '40', '41', '45'].map(id => id + '.json'));
for (const name of files) {
  const { entry } = pairs.find(p => p.entry.id + '.json' === name);
  const { manuscript, ...settings } = require(path.join(retry, name));
  const { kind, sound, length } = entry.brief;
  assert.deepEqual(settings, { kind, sound, length });
  check({ ...entry, manuscript });
}
console.log('PASS 100 paired activities and 8 standalone rewrites in the current Studio player');
