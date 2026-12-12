// Exercise the QML library in isolation. Only the Qt pragma is omitted.
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { strict as assert } from 'node:assert';

const path = new URL('../shell-plugins/tablet/SwipeDict.js', import.meta.url);
const source = readFileSync(path, 'utf8').replace(/^\.pragma library\s*/, '');
const { KEY_POS_EN, matchSwipe } = runInNewContext(
  source + '\n;({KEY_POS_EN, matchSwipe})'
);
for (const word of ['linux', 'draw', 'omarchy']) {
  const points = [...word].map(k => KEY_POS_EN[k]);
  const candidates = matchSwipe(points, word[0], word.at(-1), false);
  assert.equal(candidates[0], word);
  console.log(word, '→', candidates.join(' · '));
}
