// Run with: npm test

import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import {
  DAILY_ID_BASE,
  FLOOR_OF_GOLD,
  LEVEL_IDS,
  WEEK_POINTS,
  askedDay,
  circuitOfDay,
  dateOf,
  dayFromPostData,
  dayOf,
  dayPostKey,
  getInit,
  getLeaderboard,
  hasDailyTrack,
  levelOfDay,
  medalOf,
  minTimeOf,
  readPlayer,
  recapOf,
  runDayOf,
  tallyDay,
  weekDays,
  weekdayOf,
  msUntilNextDay,
  seedOf,
  submitRun,
} from './daily.ts';
import { bendRadius } from './circuit-shape.ts';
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

// devvit.json's cron is what puts each day's post up. Until 2026-12-03 it ran
// once, at 00:00 UTC: one chance, on the day boundary itself. Daily Circuit #18
// never went up, and nothing was logged (a run that did not happen, or came a
// moment early and found the day before's post, leaves no trace).
test('the daily post is tried every hour, clear of the day boundary', () => {
  const config = JSON.parse(readFileSync(new URL('../../devvit.json', import.meta.url), 'utf8'));
  const [minute = '', hour, ...rest] = String(config.scheduler.tasks['daily-post'].cron).split(' ');
  assert.equal(hour, '*', 'every hour, so a run that is missed or fails is made up within the hour');
  assert.deepEqual(rest, ['*', '*', '*'], 'every day');
  assert.match(minute, /^\d+$/, 'one fixed minute past the hour');
  const newDay = Date.UTC(2026, 11, 3);
  const firstRun = newDay + Number(minute) * 60_000;
  assert.equal(dayOf(firstRun - 60_000), dayOf(newDay), 'the day\'s first run, even a minute early, is on the new day');
});

// An install or an upgrade puts today's post up if it is missing, so shipping
// a version also puts a missed day right (2026-12-03, the user: post #18 now).
test('installs and upgrades post today\'s circuit; every endpoint in devvit.json is served', () => {
  const config = JSON.parse(readFileSync(new URL('../../devvit.json', import.meta.url), 'utf8'));
  const server = readFileSync(new URL('./index.ts', import.meta.url), 'utf8');
  assert.equal(config.triggers.onAppInstall, '/internal/triggers/on-app-install');
  assert.equal(config.triggers.onAppUpgrade, '/internal/triggers/on-app-upgrade');
  const endpoints: string[] = [
    ...Object.values(config.triggers),
    ...Object.values(config.scheduler.tasks).map((task) => (task as { endpoint: string }).endpoint),
    ...config.menu.items.map((item: { endpoint: string }) => item.endpoint),
  ] as string[];
  for (const endpoint of endpoints) assert.ok(server.includes(`app.post('${endpoint}'`), `index.ts serves ${endpoint}`);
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
    const [tier, , , gold, silver, bronze, waypoints] = DAILY_TRACKS[day - 1] as (typeof DAILY_TRACKS)[number];
    assert.ok(gold > 0 && gold < silver && silver < bronze, `medal times day ${day}`);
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

test('the splash outline eases its bends like the game: no spikes on the hard days', () => {
  for (let day = 7; day <= 56; day += 7) {
    const shape = circuitOfDay(day);
    assert.ok(shape);
    const n = shape.points.length / 2;
    const at = (i: number): [number, number] => {
      const k = ((i % n) + n) % n;
      return [shape.points[k * 2] as number, shape.points[k * 2 + 1] as number];
    };
    for (let i = 0; i < n; i++) {
      const r = bendRadius(at(i - 1), at(i), at(i + 1));
      assert.ok(r >= shape.roadWidth / 2, `day ${day}: a ${r.toFixed(0)} px bend at point ${i}`);
    }
  }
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
  // Another day's circuit counts only up to today: not a hand-made level, not a future day's.
  for (const level of [0, 7, -1, '1001', undefined, null, 2.5, LEVEL_IDS[0], levelOfDay(2)]) {
    const result = await submitRun(store, 1, 'ana', level, 60_000, DAY_1);
    assert.equal(result.accepted, false, `level ${String(level)}`);
  }
  assert.equal((await dailyRun(store, 1, null, 60_000, DAY_1)).accepted, false);
  assert.equal((await dailyRun(store, 2, 'ana', 60_000, DAY_1)).accepted, false, 'future day');
  assert.equal((await getInit(store, 1, 'ana', DAY_1)).players, 0);
  assert.equal((await getLeaderboard(store, 1, 'ana', 'week')).players, 0);
});

test('a past circuit raced in a later post goes on its own day, never the streak', async () => {
  const store = new MemoryStore();
  await dailyRun(store, 5, 'ana', 60_000, noonOf(5));
  const result = await submitRun(store, 6, 'ana', levelOfDay(3), 50_000, noonOf(6));
  assert.equal(result.accepted, true);
  assert.deepEqual(result.me, { rank: 1, name: 'ana', timeMs: 50_000 });
  assert.deepEqual(result.streak, { current: 1, best: 1 });
  assert.equal((await getLeaderboard(store, 3, 'ana', 'day')).me?.timeMs, 50_000);
  assert.equal((await getLeaderboard(store, 6, null, 'day')).players, 0);
});

test('a past circuit is judged against its own day’s floor, not the post’s', async () => {
  assert.ok(minTimeOf(3) < 20_000 && 20_000 < minTimeOf(6), 'the times below sit between the two floors');
  const store = new MemoryStore();
  const between = await submitRun(store, 6, 'ana', levelOfDay(3), 20_000, noonOf(6));
  assert.equal(between.accepted, true, 'above day 3’s floor, though under day 6’s');
  const under = await submitRun(store, 6, 'ben', levelOfDay(3), minTimeOf(3) - 1, noonOf(6));
  assert.equal(under.accepted, false, 'under day 3’s own floor');
  assert.equal((await submitRun(store, 6, 'cy', levelOfDay(6), 20_000, noonOf(6))).accepted, false, 'day 6’s own floor still holds');
});

test('today’s circuit raced in an older post extends the streak', async () => {
  const store = new MemoryStore();
  await dailyRun(store, 5, 'ana', 60_000, noonOf(5));
  const result = await submitRun(store, 2, 'ana', levelOfDay(6), 60_000, noonOf(6));
  assert.deepEqual(result.streak, { current: 2, best: 2 });
});

test('a future day, day 0 and an id past the bank are refused', async () => {
  const store = new MemoryStore();
  for (const level of [levelOfDay(7), DAILY_ID_BASE, DAILY_ID_BASE + DAILY_TRACKS.length + 1]) {
    const result = await submitRun(store, 6, 'ana', level, 60_000, noonOf(6));
    assert.equal(result.accepted, false, `level ${level}`);
  }
});

test('boards can be asked for any day up to today', () => {
  assert.equal(askedDay(6, '3', 6), 3);
  for (const bad of ['7', '0', 'x', '2.5', undefined, '-1']) assert.equal(askedDay(6, bad, 6), 6, String(bad));
  assert.equal(runDayOf(6, levelOfDay(3)), 3);
  assert.equal(runDayOf(6, 5), 6);
});

test('init tells the game today’s number', async () => {
  assert.equal((await getInit(new MemoryStore(), 2, 'ana', noonOf(6))).currentDay, 6);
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

test('a time far under the circuit’s gold is turned away (no made-up records)', async () => {
  // Day 1's gold is 38.5 s: nothing under half of it is believable.
  const floor = minTimeOf(1);
  assert.equal(floor, Math.round(38_500 * FLOOR_OF_GOLD));
  const store = new MemoryStore();
  assert.equal((await dailyRun(store, 1, 'ana', 5_001, DAY_1)).accepted, false);
  assert.equal((await dailyRun(store, 1, 'ana', floor - 1, DAY_1)).accepted, false);
  assert.equal((await dailyRun(store, 1, 'ana', floor, DAY_1)).accepted, true);
  // Every generated day has a floor well over the old 5 s, and well under its gold.
  for (let day = 1; day <= DAILY_TRACKS.length; day++) {
    const gold = (DAILY_TRACKS[day - 1] as (typeof DAILY_TRACKS)[number])[3] * 1000;
    assert.ok(minTimeOf(day) > 5_000 && minTimeOf(day) <= gold * 0.5, `day ${day}`);
  }
  // Past the generated days only the old sanity bound is left.
  assert.equal(minTimeOf(DAILY_TRACKS.length + 1), 5_000);
});

test('medals follow the game: at or under gold, silver, bronze', () => {
  // Day 1: gold 38.5 s, silver 49, bronze 63.
  assert.equal(medalOf(1, 38_500), 'gold');
  assert.equal(medalOf(1, 38_501), 'silver');
  assert.equal(medalOf(1, 49_000), 'silver');
  assert.equal(medalOf(1, 63_000), 'bronze');
  assert.equal(medalOf(1, 63_001), null);
  assert.equal(medalOf(DAILY_TRACKS.length + 1, 1_000), null, 'a hand-made fallback day: no medal');
});

test('the player’s record counts each circuit once and keeps its best medal', async () => {
  const store = new MemoryStore();
  await dailyRun(store, 1, 'ana', 60_000, DAY_1);   // bronze
  let ana = await readPlayer(store, 'ana');
  assert.deepEqual([ana.days, ana.gold, ana.silver, ana.bronze], [1, 0, 0, 1]);
  await dailyRun(store, 1, 'ana', 45_000, DAY_1);   // silver now
  await dailyRun(store, 1, 'ana', 50_000, DAY_1);   // slower: nothing changes
  ana = await readPlayer(store, 'ana');
  assert.deepEqual([ana.days, ana.gold, ana.silver, ana.bronze], [1, 0, 1, 0]);
  await dailyRun(store, 2, 'ana', 90_000, noonOf(2));   // a finish without a medal
  ana = await readPlayer(store, 'ana');
  assert.deepEqual([ana.days, ana.gold, ana.silver, ana.bronze], [2, 0, 1, 0]);
  assert.equal(ana.streak, 2, 'the streak still counts as before');
  const init = await getInit(store, 2, 'ana', noonOf(2));
  assert.deepEqual(init.career, { days: 2, gold: 0, silver: 1, bronze: 0, wins: 0, weeks: 0 });
  assert.equal((await getInit(store, 2, null, noonOf(2))).career, null, 'logged out: no record');
});

test('a day’s winner, and a week’s champion on Sunday, are counted once', async () => {
  const store = new MemoryStore();
  for (let day = 1; day <= 7; day++) {
    await dailyRun(store, day, 'ana', 70_000, noonOf(day));
    await dailyRun(store, day, 'ben', day <= 4 ? 60_000 : 80_000, noonOf(day));
  }
  for (let day = 1; day <= 7; day++) {
    await tallyDay(store, day);
    await tallyDay(store, day);   // the cron, the menu and the install can all get there
  }
  const [ana, ben] = [await readPlayer(store, 'ana'), await readPlayer(store, 'ben')];
  assert.deepEqual([ben.wins, ana.wins], [4, 3]);
  // Week 1: ben 4 x 25 + 3 x 18 = 154, ana 3 x 25 + 4 x 18 = 147.
  assert.deepEqual([ben.weeks, ana.weeks], [1, 0]);
});

test('the recap: yesterday’s podium, and last week’s champions on a Monday', async () => {
  const store = new MemoryStore();
  assert.equal(await recapOf(store, 1), null, 'day 1 has no yesterday');
  assert.equal(await recapOf(store, 3), null, 'nobody raced yesterday');
  const names = ['ana', 'ben', 'cat', 'dan'];
  for (let day = 1; day <= 7; day++) {
    for (const [i, name] of names.entries()) await dailyRun(store, day, name, 60_000 + i * 1_000, noonOf(day));
  }
  const tuesday = await recapOf(store, 2);
  assert.deepEqual(tuesday?.podium.map((row) => row.name), ['ana', 'ben', 'cat']);
  assert.deepEqual(tuesday?.champions, []);
  const monday = await recapOf(store, 8);
  assert.equal(monday?.day, 7);
  assert.deepEqual(monday?.champions.map((row) => [row.name, row.points]), [['ana', 175], ['ben', 126], ['cat', 105]]);
});

test('the week strip: each day of the post’s week with the viewer’s time, medal and post', async () => {
  const store = new MemoryStore();
  await store.set(dayPostKey(1), 't3_one');
  await store.set(dayPostKey(3), 't3_three');
  await dailyRun(store, 1, 'ana', 38_000, noonOf(3));   // gold, raced on Wednesday
  const { week } = await getInit(store, 3, 'ana', noonOf(3));
  assert.deepEqual(week.map((d) => d.weekday), ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN']);
  assert.deepEqual(week[0], { day: 1, weekday: 'MON', timeMs: 38_000, medal: 'gold', postId: 't3_one', ahead: false });
  assert.deepEqual(week[1], { day: 2, weekday: 'TUE', timeMs: null, medal: null, postId: null, ahead: false });
  assert.equal(week[2]?.postId, 't3_three');
  assert.deepEqual(week.map((d) => d.ahead), [false, false, false, true, true, true, true]);
  const loggedOut = await getInit(store, 3, null, noonOf(3));
  assert.ok(loggedOut.week.every((d) => d.timeMs === null && d.medal === null));
});
