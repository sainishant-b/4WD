// Run with: npm test

import assert from 'node:assert/strict';
import { test } from 'node:test';
import { getInit, levelOfDay, submitRun } from './daily.ts';
import { MemoryStore } from './memory-store.ts';
import {
  COMMENT_COOLDOWN_SECONDS,
  MAX_WORDS,
  attributed,
  commentBody,
  markJoined,
  scoreLine,
  takeCommentSlot,
  threadText,
} from './social.ts';

const DAY_MS = 86_400_000;
const DAY_1 = Date.UTC(2026, 10, 16, 12);
const noonOf = (day: number) => DAY_1 + (day - 1) * DAY_MS;

test('the score line carries the time, the circuit, the place and a streak worth showing', () => {
  const me = { rank: 5, name: 'driver', timeMs: 41_234 };
  assert.equal(
    scoreLine(12, me, 30, { current: 3, best: 4 }),
    '🏁 0:41.23 on fourwd Daily Circuit #12 · #5 of 30 · 🔥 3-day streak',
  );
  // A one-day streak is just a finish: no flame.
  assert.equal(scoreLine(12, me, 30, { current: 1, best: 1 }), '🏁 0:41.23 on fourwd Daily Circuit #12 · #5 of 30');
  // A medal leads the line instead of the flag.
  assert.equal(
    scoreLine(12, me, 30, { current: 1, best: 1 }, 'silver'),
    '🥈 0:41.23 on fourwd Daily Circuit #12 · #5 of 30',
  );
});

test('just the time goes in the times thread; the player\'s own words make it a comment of its own', () => {
  const line = '🏁 0:41.23 on fourwd Daily Circuit #12 · #5 of 30';
  assert.deepEqual(commentBody(undefined, line), { text: line, standalone: false });
  assert.deepEqual(commentBody('   ', line), { text: line, standalone: false });
  assert.deepEqual(commentBody(42, line), { text: line, standalone: false });
  assert.deepEqual(commentBody('  Pivoted the hairpin!  ', line), {
    text: `Pivoted the hairpin!\n\n${line}`,
    standalone: true,
  });
  const long = commentBody('x'.repeat(MAX_WORDS + 100), line);
  assert.equal(long.text, `${'x'.repeat(MAX_WORDS)}\n\n${line}`);
});

test('a comment posted from the app account names its player', () => {
  assert.equal(attributed('🏁 0:41.23', 'driver'), '🏁 0:41.23\n\n— u/driver');
});

test('the times thread tells players where their times go', () => {
  assert.match(threadText(12), /Daily Circuit #12/);
  assert.match(threadText(12), /COMMENT/);
  assert.doesNotMatch(threadText(12), /podium|championship/, 'nothing to recall: no recap');
});

test('the times thread recalls yesterday’s podium, and on a Monday last week’s champions', () => {
  const podium = [
    { rank: 1, name: 'ana', timeMs: 38_120 },
    { rank: 2, name: 'ben', timeMs: 39_500 },
  ];
  const text = threadText(13, { day: 12, podium, champions: [] });
  assert.match(text, /\n\n\*\*Yesterday's podium, Circuit #12:\*\* 🥇 u\/ana 0:38\.12 · 🥈 u\/ben 0:39\.50$/);
  const monday = threadText(15, {
    day: 14,
    podium,
    champions: [
      { rank: 1, name: 'cat', timeMs: 0, points: 87 },
      { rank: 2, name: 'ana', timeMs: 0, points: 70 },
      { rank: 3, name: 'ben', timeMs: 0, points: 61 },
    ],
  });
  assert.match(monday, /🏆 \*\*Last week's championship:\*\* 🥇 u\/cat 87 pts · 🥈 u\/ana 70 pts · 🥉 u\/ben 61 pts$/);
});

test('one comment per player per cooldown, so a double tap never posts twice', async () => {
  const store = new MemoryStore();
  const t0 = noonOf(3);
  assert.equal(await takeCommentSlot(store, 'driver', t0), true);
  assert.equal(await takeCommentSlot(store, 'driver', t0 + 1_000), false);
  assert.equal(await takeCommentSlot(store, 'someone_else', t0 + 1_000), true);
  assert.equal(await takeCommentSlot(store, 'driver', t0 + COMMENT_COOLDOWN_SECONDS * 1000 + 1), true);
});

test('JOIN is remembered, so the card stops offering it', async () => {
  const store = new MemoryStore();
  const day = 3;
  await submitRun(store, day, 'driver', levelOfDay(day), 60_000, noonOf(day));
  assert.equal((await getInit(store, day, 'driver', noonOf(day))).joined, false);
  await markJoined(store, 'driver');
  const init = await getInit(store, day, 'driver', noonOf(day));
  assert.equal(init.joined, true);
  assert.equal(init.streak.current, 1, 'joining keeps the rest of the player record');
  assert.equal((await getInit(store, day, null, noonOf(day))).joined, false, 'logged out: never joined');
});
