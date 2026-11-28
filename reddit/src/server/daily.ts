// Daily Circuit rules: which day a moment belongs to, which circuit is that
// day's (a new generated one every day, its difficulty set by the weekday:
// Monday the easiest, Sunday the hardest), the two leaderboards (the day's
// times, and the week's championship) and each player's streak. Every time on
// them is a ranked race: ONE lap (the game's casual 3-lap races are never sent).
//
// No Devvit imports here on purpose: everything takes a `Store`, which Devvit's
// redis client satisfies in production and tools/serve-local.ts fakes in memory.

import type {
  Board,
  CircuitShape,
  InitResponse,
  LeaderboardResponse,
  Row,
  RunResponse,
  Streak,
} from '../shared/api.ts';
import { circuitShape } from './circuit-shape.ts';
import { DAILY_TRACKS } from './daily-tracks.ts';

/** The subset of Devvit's redis client this module uses. */
export interface Store {
  get(key: string): Promise<string | undefined>;
  set(key: string, value: string): Promise<unknown>;
  expire(key: string, seconds: number): Promise<unknown>;
  hGetAll(key: string): Promise<Record<string, string>>;
  hSet(key: string, fieldValues: Record<string, string>): Promise<unknown>;
  hDel(key: string, fields: string[]): Promise<unknown>;
  zAdd(key: string, ...members: { member: string; score: number }[]): Promise<unknown>;
  zRem(key: string, members: string[]): Promise<unknown>;
  zScore(key: string, member: string): Promise<number | undefined>;
  zRank(key: string, member: string): Promise<number | undefined>;
  zCard(key: string): Promise<number>;
  zRange(
    key: string,
    start: number,
    stop: number,
    options?: { by: 'rank' | 'score' | 'lex'; reverse?: boolean },
  ): Promise<{ member: string; score: number }[]>;
}

const DAY_MS = 86_400_000;
/** Daily Circuit #1 is this UTC date (a Monday). Days roll over at 00:00 UTC. */
const FIRST_DAY_UTC = Date.UTC(2026, 10, 16);

const WEEKDAYS = ['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY', 'SATURDAY', 'SUNDAY'] as const;

/**
 * The seven hand-made levels by permanent id, Monday's first. Must match
 * `LEVELS[i].id` in scripts/game_data.gd. Since the generated circuits
 * (2026-11-27) they are only a day's circuit past the last generated day.
 */
export const LEVEL_IDS: readonly number[] = [17, 18, 19, 20, 21, 22, 23];

/** A generated circuit's permanent id is this plus its day (game_data.gd DAILY_ID_BASE). */
export const DAILY_ID_BASE = 1000;

/** The week's championship: points for places 1..10 on a day's board. */
export const WEEK_POINTS: readonly number[] = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1];

/** Rows returned when the caller does not ask for a number. */
export const TOP_COUNT = 10;
const MAX_ROWS = 50;
/** Sanity bounds on a reported race time; the client is not trusted. */
const MIN_TIME_MS = 5_000;
const MAX_TIME_MS = 30 * 60_000;
/** Day boards and streaks are dropped after this long without activity. */
export const RETENTION_SECONDS = 90 * 24 * 60 * 60;

export function dayOf(nowMs: number): number {
  return Math.floor((nowMs - FIRST_DAY_UTC) / DAY_MS) + 1;
}

/**
 * Milliseconds from `nowMs` until the next Daily Circuit starts. Sent as a
 * duration, not a clock time, so a player's wrong device clock cannot skew
 * the countdown the game shows.
 */
export function msUntilNextDay(nowMs: number): number {
  return FIRST_DAY_UTC + dayOf(nowMs) * DAY_MS - nowMs;
}

export function dateOf(day: number): string {
  return new Date(FIRST_DAY_UTC + (day - 1) * DAY_MS).toISOString().slice(0, 10);
}

/** Integer hash of the day number, so neighbouring days get unrelated seeds. */
export function seedOf(day: number): number {
  let x = (day + 0x9e3779b9) | 0;
  x = Math.imul(x ^ (x >>> 16), 0x85ebca6b);
  x = Math.imul(x ^ (x >>> 13), 0xc2b2ae35);
  return (x ^ (x >>> 16)) >>> 0;
}

/** 0 = Monday ... 6 = Sunday, for `day`'s UTC date. */
export function weekdayOf(day: number): number {
  return (new Date(FIRST_DAY_UTC + (day - 1) * DAY_MS).getUTCDay() + 6) % 7;
}

/** True when `day` has a generated circuit (tools/daily_tracks.gd made them). */
export function hasDailyTrack(day: number): boolean {
  return Number.isInteger(day) && day >= 1 && day <= DAILY_TRACKS.length;
}

/**
 * The permanent id of `day`'s circuit: its generated circuit, or past the last
 * of those the hand-made level for its weekday (Monday's the easiest).
 */
export function levelOfDay(day: number): number {
  if (hasDailyTrack(day)) return DAILY_ID_BASE + day;
  return LEVEL_IDS[weekdayOf(day) % LEVEL_IDS.length] as number;
}

/** `day`'s generated circuit's outline for the splash, or null. */
export function circuitOfDay(day: number): CircuitShape | null {
  if (!hasDailyTrack(day)) return null;
  const [tier, topSpeed, roadWidth, waypoints] = DAILY_TRACKS[day - 1] as (typeof DAILY_TRACKS)[number];
  return circuitShape({
    id: DAILY_ID_BASE + day,
    name: `Circuit #${day}`,
    laps: 1,
    weekday: WEEKDAYS[(tier - 1) % 7] as string,
    tier,
    topSpeed,
    roadWidth,
    waypoints,
  });
}

/** The week `day` belongs to: 0 for days 1-7 (a Monday to a Sunday), and so on. */
export function weekOf(day: number): number {
  return Math.floor((day - 1) / 7);
}

/** The days of `day`'s week, Monday's first. */
export function weekDays(day: number): number[] {
  const monday = weekOf(day) * 7 + 1;
  return [0, 1, 2, 3, 4, 5, 6].map((k) => monday + k);
}

export function postTitle(day: number): string {
  const label = new Date(FIRST_DAY_UTC + (day - 1) * DAY_MS).toLocaleDateString('en-US', {
    month: 'short',
    day: 'numeric',
    timeZone: 'UTC',
  });
  return `fourwd: Daily Circuit #${day} (${label})`;
}

/** The post's day if it carries one, else today. */
export function dayFromPostData(postData: unknown, nowMs: number): number {
  if (typeof postData === 'object' && postData !== null && 'day' in postData) {
    const day = (postData as { day: unknown }).day;
    if (typeof day === 'number' && Number.isInteger(day) && day >= 1) return day;
  }
  return dayOf(nowMs);
}

// Sorted sets, member = username, score = time in ms (lowest ranks first).
// The keys carry a tag so older times never mix with these: `1lap` from
// 2026-11-20 (before, races were three laps on smaller tracks), then `wide`
// from 2026-11-22 (roads 30% wider, cars 20% slower, boost pads), then `grip`
// from 2026-11-23 (the steering fix), then `auto` from 2026-11-25 (the car
// drives itself), then `daily` from 2026-11-27 (a generated circuit every day;
// the level and overall boards went, the week's championship came). Change the
// tag when the circuits or the car's speed change for everyone.
const BOARD_TAG = 'daily';
const dayKey = (day: number) => `${BOARD_TAG}:board:${day}`;
/** A player's streak, and their streak-flair choice (see flair.ts). */
export const playerKey = (name: string) => `player:${name}`;
/** Holds the post id once a day's post exists, so it is only created once. */
export const dayPostKey = (day: number) => `daypost:${day}`;

function rowsLimit(limit: number): number {
  return Math.max(1, Math.min(MAX_ROWS, Math.floor(limit) || TOP_COUNT));
}

async function readDayBoard(
  store: Store,
  day: number,
  username: string | null,
  limit: number = TOP_COUNT,
): Promise<Board> {
  const key = dayKey(day);
  const [players, range] = await Promise.all([
    store.zCard(key),
    store.zRange(key, 0, rowsLimit(limit) - 1, { by: 'rank' }),
  ]);
  const top: Row[] = range.map((entry, i) => ({ rank: i + 1, name: entry.member, timeMs: entry.score }));
  let me: Row | null = null;
  if (username) {
    const [score, rank] = await Promise.all([store.zScore(key, username), store.zRank(key, username)]);
    if (score !== undefined && rank !== undefined) me = { rank: rank + 1, name: username, timeMs: score };
  }
  return { kind: 'day', levelId: levelOfDay(day), players, top, me };
}

/**
 * The championship of `day`'s week: every day of it (Monday to Sunday) gives
 * its top 10 WEEK_POINTS by place. Most points first; then more wins; then by
 * name. Live: today's places still move until the day ends. Everyone with
 * points is ranked (at most 70 a week), so `me` is exact.
 */
async function readWeekBoard(
  store: Store,
  day: number,
  username: string | null,
  limit: number = TOP_COUNT,
): Promise<Board> {
  const tops = await Promise.all(
    weekDays(day).map((d) => store.zRange(dayKey(d), 0, WEEK_POINTS.length - 1, { by: 'rank' })),
  );
  const tally = new Map<string, { points: number; wins: number }>();
  for (const top of tops) {
    top.forEach((entry, place) => {
      const t = tally.get(entry.member) ?? { points: 0, wins: 0 };
      t.points += WEEK_POINTS[place] as number;
      if (place === 0) t.wins += 1;
      tally.set(entry.member, t);
    });
  }
  const standings = [...tally.entries()]
    .sort(([an, a], [bn, b]) => b.points - a.points || b.wins - a.wins || (an < bn ? -1 : an > bn ? 1 : 0))
    .map(([name, t], i): Row => ({ rank: i + 1, name, timeMs: 0, points: t.points }));
  const me = username ? (standings.find((row) => row.name === username) ?? null) : null;
  return {
    kind: 'week',
    levelId: null,
    players: standings.length,
    top: standings.slice(0, rowsLimit(limit)),
    me,
  };
}

/** How many of `day`'s week's circuits the player has a time on. */
async function weekDoneOf(store: Store, day: number, username: string | null): Promise<number> {
  if (!username) return 0;
  const scores = await Promise.all(weekDays(day).map((d) => store.zScore(dayKey(d), username)));
  return scores.filter((s) => s !== undefined).length;
}

export type PlayerRecord = {
  streak: number;
  best: number;
  lastDay: number;
  flairOn: boolean;
  /** Tapped JOIN on a results card (social.ts); the card stops offering it. */
  joined: boolean;
};

export async function readPlayer(store: Store, username: string): Promise<PlayerRecord> {
  const raw = await store.hGetAll(playerKey(username));
  return {
    streak: Number(raw.streak ?? 0) || 0,
    best: Number(raw.best ?? 0) || 0,
    lastDay: Number(raw.lastDay ?? 0) || 0,
    flairOn: raw.flair === '1',
    joined: raw.joined === '1',
  };
}

async function flairOnFor(store: Store, username: string | null): Promise<boolean> {
  return username ? (await readPlayer(store, username)).flairOn : false;
}

async function joinedFor(store: Store, username: string | null): Promise<boolean> {
  return username ? (await readPlayer(store, username)).joined : false;
}

/** A streak is alive if its latest finish was today or yesterday. */
export function visibleStreak(player: PlayerRecord, today: number): Streak {
  const alive = player.lastDay >= today - 1;
  return { current: alive ? player.streak : 0, best: player.best };
}

async function streakOf(store: Store, username: string | null, today: number): Promise<Streak> {
  return username ? visibleStreak(await readPlayer(store, username), today) : { current: 0, best: 0 };
}

export async function getInit(
  store: Store,
  day: number,
  username: string | null,
  nowMs: number,
): Promise<InitResponse> {
  const today = dayOf(nowMs);
  const [board, streak, weekDone, flairOn, joined] = await Promise.all([
    readDayBoard(store, day, username),
    streakOf(store, username, today),
    weekDoneOf(store, day, username),
    flairOnFor(store, username),
    joinedFor(store, username),
  ]);
  return {
    day,
    seed: seedOf(day),
    date: dateOf(day),
    isToday: day === today,
    levelId: levelOfDay(day),
    today: circuitOfDay(day),
    username,
    avatar: null,   // filled in by the caller (avatars.ts needs Reddit's lookup)
    me: board.me,
    streak,
    players: board.players,
    top: board.top,
    weekDone,
    nextCircuitInMs: msUntilNextDay(nowMs),
    flairOn,
    joined,
    subreddit: '',   // filled in by the caller (the subreddit comes from Devvit's context)
  };
}

/** One leaderboard: `day` (this post's day's times) or `week` (anything else). */
export async function getLeaderboard(
  store: Store,
  day: number,
  username: string | null,
  kind: unknown = 'day',
  limit: number = TOP_COUNT,
): Promise<LeaderboardResponse> {
  const board = kind === 'day'
    ? await readDayBoard(store, day, username, limit)
    : await readWeekBoard(store, day, username, limit);
  return {
    ...board,
    day,
    weekDone: await weekDoneOf(store, day, username),
    weekTotal: 7,
  };
}

export function isValidTime(timeMs: unknown): timeMs is number {
  return (
    typeof timeMs === 'number' &&
    Number.isFinite(timeMs) &&
    timeMs >= MIN_TIME_MS &&
    timeMs <= MAX_TIME_MS
  );
}

/**
 * Records a finished race on `levelId`, which must be `day`'s circuit (a
 * Reddit post races only its day's). The day board keeps the player's best
 * time; the streak advances on the first finish of the current day only, so
 * replaying an old post never extends it. The week's championship is worked
 * out from the day boards when read.
 */
export async function submitRun(
  store: Store,
  day: number,
  username: string | null,
  levelId: unknown,
  timeMs: unknown,
  nowMs: number,
): Promise<RunResponse> {
  const today = dayOf(nowMs);
  const valid =
    username !== null && username !== '' && isValidTime(timeMs) && levelId === levelOfDay(day) && day <= today;

  let improved = false;
  let player: PlayerRecord | null = null;

  if (valid) {
    const name = username as string;
    const time = Math.round(timeMs as number);
    const key = dayKey(day);
    const dayBest = await store.zScore(key, name);
    improved = dayBest === undefined || time < dayBest;
    if (improved) {
      await store.zAdd(key, { member: name, score: time });
      await store.expire(key, RETENTION_SECONDS);
    }
    player = await readPlayer(store, name);
    if (day === today && player.lastDay !== today) {
      player.streak = player.lastDay === today - 1 ? player.streak + 1 : 1;
      player.best = Math.max(player.best, player.streak);
      player.lastDay = today;
      await store.hSet(playerKey(name), {
        streak: String(player.streak),
        best: String(player.best),
        lastDay: String(player.lastDay),
      });
    }
    await store.expire(playerKey(name), RETENTION_SECONDS);
  }

  const [dayBoard, week, weekDone, streak] = await Promise.all([
    readDayBoard(store, day, username),
    readWeekBoard(store, day, username),
    weekDoneOf(store, day, username),
    player ? Promise.resolve(visibleStreak(player, today)) : streakOf(store, username, today),
  ]);
  return {
    accepted: valid,
    improved,
    countsForDay: valid,
    me: dayBoard.me,
    streak,
    players: dayBoard.players,
    top: dayBoard.top,
    week,
    weekDone,
    nextCircuitInMs: msUntilNextDay(nowMs),
    flairOn: player ? player.flairOn : await flairOnFor(store, username),
  };
}
