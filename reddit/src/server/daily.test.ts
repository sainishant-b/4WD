// Run with: npm test

import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  DAILY_ID_BASE,
  LEVEL_IDS,
  WEEK_POINTS,
  circuitOfDay,
  dateOf,
  dayFromPostData,
  dayOf,
  getInit,
  getLeaderboard,
  hasDailyTrack,
  levelOfDay,
  weekDays,
  weekdayOf,
  msUntilNextDay,
  seedOf,
  submitRun,
} from './daily.ts';
import { DAILY_TRACKS } from './daily-tracks.ts';
import { MemoryStore } from './memory-store.ts';

const DAY_MS = 86_400_000;
/** Noon UTC on Daily Circuit #1. */
const DAY_1 = Date.UTC(2026, 10, 16, 12);
const noonOf = (day: number) => DAY_1 + (day - 1) * DAY_MS;

/** A run on `day`'s own circuit, the only one a post's runs count on. */
const dailyRun = (store: MemoryStore, day: number, name: string | null, timeMs: unknown, now: number) =>
  submitRun(store, day, name, levelOfDay(day), timeMs, now);

test('days are numbered from launch and roll over at 00:00 UTC', () => {
  assert.equal(dayOf(Date.UTC(2026, 10, 16, 0, 0, 0)), 1);
  assert.equal(dayOf(Date.UTC(2026, 10, 16, 23, 59, 59)), 1);
  assert.equal(dayOf(Date.UTC(2026, 10, 17, 0, 0, 0)), 2);
  assert.equal(dateOf(1), '2026-11-16');
  assert.equal(dateOf(24), '2026-12-09');
});

test('the next circuit is counted down to 00:00 UTC', async () => {
  assert.equal(msUntilNextDay(Date.UTC(2026, 10, 16, 12)), 12 * 3_600_000);
  assert.equal(msUntilNextDay(Date.UTC(2026, 10, 16, 23, 59, 59)), 1_000);
  assert.equal(msUntilNextDay(Date.UTC(2026, 10, 17, 0, 0, 0)), DAY_MS);
  const store = new MemoryStore();
  assert.equal((await getInit(store, 1, 'ana', DAY_1)).nextCircuitInMs, 12 * 3_600_000);
  assert.equal((await dailyRun(store, 1, 'ana', 60_000, DAY_1)).nextCircuitInMs, 12 * 3_600_000);
});

test('every day has its own stable seed', () => {
  assert.equal(seedOf(5), seedOf(5));
  const seeds = new Set(Array.from({ length: 365 }, (_, i) => seedOf(i + 1)));
  assert.equal(seeds.size, 365);
});

test('every day has a new generated circuit, its difficulty set by the weekday', () => {
  assert.ok(DAILY_TRACKS.length >= 365, `${DAILY_TRACKS.length} days`);
  const shapes = new Set<string>();
  for (let day = 1; day <= DAILY_TRACKS.length; day++) {
    const [tier, , , waypoints] = DAILY_TRACKS[day - 1] as (typeof DAILY_TRACKS)[number];
    assert.equal(levelOfDay(day), DAILY_ID_BASE + day);
    // Day 1 was Monday 16 Nov 2026: Mondays are tier 1 (the easiest), Sundays tier 7.
    assert.equal(tier, weekdayOf(day) + 1, `day ${day}`);
    shapes.add(waypoints.join(','));
  }
  assert.equal(shapes.size, DAILY_TRACKS.length, 'no circuit repeats');
  // Harder days have narrower roads and faster cars.
  const road = (day: number) => (DAILY_TRACKS[day - 1] as (typeof DAILY_TRACKS)[number])[2];
  const speed = (day: number) => (DAILY_TRACKS[day - 1] as (typeof DAILY_TRACKS)[number])[1];
  for (let day = 2; day <= 7; day++) assert.ok(road(day) < road(day - 1), `road day ${day}`);
  for (let day = 3; day <= 7; day++) assert.ok(speed(day) > speed(day - 1), `speed day ${day}`);
});

test('past the last generated circuit the hand-made levels take turns again', () => {
  const after = DAILY_TRACKS.length + 1;
  assert.equal(hasDailyTrack(after), false);
  assert.equal(levelOfDay(after), LEVEL_IDS[weekdayOf(after)]);
  assert.equal(circuitOfDay(after), null);
  assert.equal(hasDailyTrack(0), false);
});

test('the splash gets the day circuit’s outline', () => {
  const shape = circuitOfDay(5);
  assert.ok(shape);
  assert.equal(shape.id, DAILY_ID_BASE + 5);
  assert.equal(shape.name, 'Circuit #5');
  assert.equal(shape.weekday, 'FRIDAY');
  assert.equal(shape.tier, 5);
  assert.ok(shape.points.length > 100, `${shape.points.length} numbers`);
  for (let i = 0; i < shape.points.length; i += 2) {
    assert.ok((shape.points[i] as number) >= 0 && (shape.points[i] as number) <= shape.width);
    assert.ok((shape.points[i + 1] as number) >= 0 && (shape.points[i + 1] as number) <= shape.height);
  }
  assert.ok(Math.abs(Math.hypot(...shape.startDir) - 1) < 0.01);
});

test('a post plays its own day; anything else plays today', () => {
  assert.equal(dayFromPostData({ day: 3 }, noonOf(9)), 3);
  assert.equal(dayFromPostData(undefined, noonOf(9)), 9);
  assert.equal(dayFromPostData({ day: 'x' }, noonOf(9)), 9);
  assert.equal(dayFromPostData({ day: 0 }, noonOf(9)), 9);
});

test('the day board keeps only a player’s best time and ranks fastest first', async () => {
  const store = new MemoryStore();
  await dailyRun(store, 1, 'ana', 70_000, DAY_1);
  await dailyRun(store, 1, 'ben', 60_000, DAY_1);

  const slower = await dailyRun(store, 1, 'ben', 65_000, DAY_1);
  assert.equal(slower.accepted, true);
  assert.equal(slower.improved, false);
  assert.deepEqual(slower.me, { rank: 1, name: 'ben', timeMs: 60_000 });

  const faster = await dailyRun(store, 1, 'ana', 55_000, DAY_1);
  assert.equal(faster.improved, true);
  assert.deepEqual(
    faster.top.map((row) => [row.rank, row.name, row.timeMs]),
    [
      [1, 'ana', 55_000],
      [2, 'ben', 60_000],
    ],
  );
  assert.equal(faster.players, 2);
});

test('logged-out players, impossible times and other circuits are not stored', async () => {
  const store = new MemoryStore();
  for (const bad of [0, 4_999, -1, Number.NaN, Infinity, '60000', undefined, 31 * 60_000]) {
    const result = await dailyRun(store, 1, 'ana', bad, DAY_1);
    assert.equal(result.accepted, false, `time ${String(bad)}`);
  }
  // Only the post's day's circuit counts: not a hand-made level, not another day's.
  for (const level of [0, 7, -1, '1001', undefined, null, 2.5, LEVEL_IDS[0], levelOfDay(2)]) {
    const result = await submitRun(store, 1, 'ana', level, 60_000, DAY_1);
    assert.equal(result.accepted, false, `level ${String(level)}`);
  }
  assert.equal((await dailyRun(store, 1, null, 60_000, DAY_1)).accepted, false);
  assert.equal((await dailyRun(store, 2, 'ana', 60_000, DAY_1)).accepted, false, 'future day');
  assert.equal((await getInit(store, 1, 'ana', DAY_1)).players, 0);
  assert.equal((await getLeaderboard(store, 1, 'ana', 'week')).players, 0);
});

test('the week’s championship: each day’s top 10 score 25-18-15-12-10-8-6-4-2-1', async () => {
  const store = new MemoryStore();
  // Monday (day 1): twelve drivers, d0 fastest; the last two score nothing.
  for (let i = 0; i < 12; i++) await dailyRun(store, 1, `d${i}`, 40_000 + i * 100, noonOf(1));
  // Tuesday (day 2): ana wins, d0 second, d5 third.
  await dailyRun(store, 2, 'ana', 39_000, noonOf(2));
  await dailyRun(store, 2, 'd0', 39_500, noonOf(2));
  await dailyRun(store, 2, 'd5', 39_900, noonOf(2));

  const board = await getLeaderboard(store, 2, 'd5', 'week', 50);
  assert.equal(board.kind, 'week');
  const points = Object.fromEntries(board.top.map((row) => [row.name, row.points]));
  assert.equal(points.d0, 25 + 18);
  assert.equal(points.ana, 25);
  assert.equal(points.d1, 18);
  assert.equal(points.d5, 8 + 15);
  assert.equal(points.d9, 1);
  assert.equal(points.d10, undefined, 'eleventh scores nothing');
  assert.equal(board.players, 10 + 1);
  assert.equal(board.top[0]?.name, 'd0');
  // ana and d5 have 25 and 23; d1 18; ana's win puts her above anyone level with her.
  assert.deepEqual(board.top.slice(0, 4).map((row) => row.name), ['d0', 'ana', 'd5', 'd1']);
  assert.deepEqual(board.me, { rank: 3, name: 'd5', timeMs: 0, points: 23 });
  assert.equal(board.weekDone, 2);
  assert.equal(board.weekTotal, 7);
  assert.equal((await getLeaderboard(store, 2, 'd11', 'week')).me, null, 'no points, no place');
  // The run's answer carries the standings too: ana wins Wednesday as well.
  await dailyRun(store, 3, 'd1', 39_000, noonOf(3));
  const run = await dailyRun(store, 3, 'ana', 38_000, noonOf(3));
  assert.deepEqual(run.week.me, { rank: 1, name: 'ana', timeMs: 0, points: 50 });
  assert.equal(run.weekDone, 2);
  assert.equal((await getLeaderboard(store, 3, null, 'week', 3)).top.length, 3);
});

test('level on points, more wins ranks higher; then the name', async () => {
  const store = new MemoryStore();
  // zed: one win (25). amy: 2nd (18) + 7th (6) + 10th (1) = 25, no win.
  const field = async (day: number, before: number, who: string) => {
    for (let i = 0; i < before; i++) await dailyRun(store, day, `f${day}_${i}`, 30_000 + i, noonOf(day));
    await dailyRun(store, day, who, 30_000 + before, noonOf(day));
  };
  await field(1, 0, 'zed');
  await dailyRun(store, 1, 'amy', 31_000, noonOf(1));
  await field(2, 6, 'amy');
  await field(3, 9, 'amy');
  const board = await getLeaderboard(store, 3, null, 'week', 50);
  const rank = (name: string) => board.top.find((row) => row.name === name);
  assert.equal(rank('zed')?.points, 25);
  assert.equal(rank('amy')?.points, 25);
  assert.ok((rank('zed')?.rank as number) < (rank('amy')?.rank as number), 'the winner first');
  // f2_0 also won once with 25: level on wins too, so the name decides.
  assert.ok((rank('f2_0')?.rank as number) < (rank('zed')?.rank as number));
});

test('the championship starts again each Monday', async () => {
  const store = new MemoryStore();
  assert.deepEqual(weekDays(7), [1, 2, 3, 4, 5, 6, 7]);
  assert.deepEqual(weekDays(8), [8, 9, 10, 11, 12, 13, 14]);
  await dailyRun(store, 7, 'ana', 40_000, noonOf(7));   // Sunday
  await dailyRun(store, 8, 'ben', 40_000, noonOf(8));   // Monday
  assert.deepEqual((await getLeaderboard(store, 7, null, 'week')).top.map((row) => row.name), ['ana']);
  assert.deepEqual((await getLeaderboard(store, 8, null, 'week')).top.map((row) => row.name), ['ben']);
});

test('leaderboard picks the board asked for and limits its rows', async () => {
  const store = new MemoryStore();
  for (let i = 0; i < 30; i++) await dailyRun(store, 1, `driver${i}`, 60_000 + i, DAY_1);

  const day = await getLeaderboard(store, 1, null, 'day', 25);
  assert.equal(day.kind, 'day');
  assert.equal(day.levelId, levelOfDay(1));
  assert.equal(day.top.length, 25);
  assert.equal(day.players, 30);
  assert.equal(day.top[0]?.name, 'driver0');

  assert.equal((await getLeaderboard(store, 1, null, 'day')).top.length, 10);
  assert.equal((await getLeaderboard(store, 1, null, 'day', 999)).top.length, 30);
  assert.equal((await getLeaderboard(store, 1, null, 'week', 999)).top.length, WEEK_POINTS.length);
  assert.equal((await getLeaderboard(store, 1, null, 'overall')).kind, 'week', 'anything else is the week');
});

test('streak grows on consecutive days, once per day', async () => {
  const store = new MemoryStore();
  assert.equal((await dailyRun(store, 1, 'ana', 60_000, noonOf(1))).streak.current, 1);
  assert.equal((await dailyRun(store, 1, 'ana', 59_000, noonOf(1))).streak.current, 1);
  assert.equal((await dailyRun(store, 2, 'ana', 60_000, noonOf(2))).streak.current, 2);
  assert.deepEqual((await dailyRun(store, 3, 'ana', 60_000, noonOf(3))).streak, {
    current: 3,
    best: 3,
  });
});

test('a missed day resets the streak but keeps the best', async () => {
  const store = new MemoryStore();
  await dailyRun(store, 1, 'ana', 60_000, noonOf(1));
  await dailyRun(store, 2, 'ana', 60_000, noonOf(2));

  // Day 3 skipped: on day 4 the streak already reads as broken.
  assert.deepEqual((await getInit(store, 4, 'ana', noonOf(4))).streak, { current: 0, best: 2 });
  assert.deepEqual((await dailyRun(store, 4, 'ana', 60_000, noonOf(4))).streak, {
    current: 1,
    best: 2,
  });
});

test('replaying an old post ranks but never extends the streak', async () => {
  const store = new MemoryStore();
  await dailyRun(store, 5, 'ana', 60_000, noonOf(5));

  const replay = await dailyRun(store, 2, 'ana', 50_000, noonOf(6));
  assert.equal(replay.accepted, true);
  assert.deepEqual(replay.me, { rank: 1, name: 'ana', timeMs: 50_000 });
  assert.deepEqual(replay.streak, { current: 1, best: 1 });

  const init = await getInit(store, 2, 'ana', noonOf(6));
  assert.equal(init.isToday, false);
  assert.equal(init.levelId, levelOfDay(2));
  assert.equal(init.today?.id, levelOfDay(2));
});
