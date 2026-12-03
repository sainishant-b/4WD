// Types shared by the web view (src/client) and the Devvit server (src/server).
// The Godot game reads the same JSON shapes through the page's fetch.

/**
 * One leaderboard line. `rank` is 1-based; `timeMs` is the ranked time on a
 * `day` board; on the `week` board `points` is what ranks it (timeMs is 0).
 */
export type Row = {
  rank: number;
  name: string;
  timeMs: number;
  /** Championship points this week (`week` boards only). */
  points?: number;
  /**
   * The player's Reddit avatar (snoovatar) image URL. Only on leaderboard
   * rows (GET /api/leaderboard), and only when the player has one.
   */
  avatar?: string;
};

/** A medal on a day's circuit: its times come from a bot's lap (tools/daily_tracks.gd). */
export type Medal = 'gold' | 'silver' | 'bronze';

/** One day of the post's week, for the splash's week strip. */
export type WeekDay = {
  day: number;
  /** "MON" ... "SUN". */
  weekday: string;
  /** The viewer's best on that day's circuit, or null. */
  timeMs: number | null;
  medal: Medal | null;
  /** That day's post ("t3_..."), or null when it has none (yet). */
  postId: string | null;
  /** True for a day that has not started yet. */
  ahead: boolean;
};

/**
 * A player's record over every Daily Circuit (counted from 2026-11-30): the
 * circuits finished, the best medal on each, and the days and weeks won.
 */
export type Career = {
  days: number;
  gold: number;
  silver: number;
  bronze: number;
  /** Days ended in first place on that day's board. */
  wins: number;
  /** Weeks ended in first place in the WEEK championship. */
  weeks: number;
};

export type Streak = {
  /** Consecutive days finished, counting today or yesterday as the latest. */
  current: number;
  best: number;
};

/**
 * Which ranking a board holds:
 *  - `day`   best time on that day's circuit (a new generated circuit a day),
 *  - `week`  the week's championship (Monday's circuit to Sunday's): each
 *            day's top 10 score 25-18-15-12-10-8-6-4-2-1 points; most points
 *            first. Live: today's points can still change until 00:00 UTC.
 */
export type BoardKind = 'day' | 'week';

export type Board = {
  kind: BoardKind;
  /** The day's circuit's permanent id (`day`); null for `week`. */
  levelId: number | null;
  players: number;
  top: Row[];
  /** The viewer's own line, or null when logged out or not ranked on it. */
  me: Row | null;
};

/**
 * A circuit's outline for the post's splash (the shape of the generated
 * src/client/tracks.ts entries, plus the day's difficulty tier).
 */
export type CircuitShape = {
  id: number;
  name: string;
  /** Laps in a ranked race. */
  laps: number;
  /** The weekday it is the circuit of, e.g. "MONDAY". */
  weekday: string;
  /** Difficulty, 1 (Monday, the easiest) .. 7 (Sunday, the hardest). */
  tier: number;
  topSpeed: number;
  /** Road width, in the same units as the points. */
  roadWidth: number;
  /** Size of the box the points sit in (origin top-left, y down). */
  width: number;
  height: number;
  /** The start/finish line's centre, and the direction of travel there. */
  start: [number, number];
  startDir: [number, number];
  /** The closed centre line as x, y pairs. */
  points: number[];
};

/** GET /api/init — everything the splash and the game need to start. */
export type InitResponse = {
  /** Daily Circuit number this post belongs to (1 = launch day). */
  day: number;
  /** Deterministic seed for `day`; same for every player. */
  seed: number;
  /** UTC date of `day`, as YYYY-MM-DD. */
  date: string;
  /** False when the post is an older circuit: still playable, no streak. */
  isToday: boolean;
  /** Today's number (UTC), so the game knows which days are past. */
  currentDay: number;
  /**
   * The permanent id of this day's circuit: 1000 + day for a generated one,
   * else (a day past the generated ones) one of the seven hand-made levels.
   */
  levelId: number;
  /** This day's generated circuit's outline for the splash; null for a hand-made one. */
  today: CircuitShape | null;
  /** Null when the viewer is logged out (can play, cannot rank). */
  username: string | null;
  /** The viewer's Reddit avatar (snoovatar) image URL; null when logged out or they have none. */
  avatar: string | null;
  /** The viewer's line on this day's board. */
  me: Row | null;
  streak: Streak;
  /** Players and top times on this day's board. */
  players: number;
  top: Row[];
  /** How many of this week's circuits the viewer has a time on (of 7). */
  weekDone: number;
  /** Milliseconds until the next Daily Circuit starts (00:00 UTC), as of the response. */
  nextCircuitInMs: number;
  /** True when the viewer has opted in to showing their streak as user flair. */
  flairOn: boolean;
  /** True once the viewer tapped JOIN on a results card (the card stops offering it). */
  joined: boolean;
  /** The subreddit the post is in, without "r/" (for the JOIN button's label). */
  subreddit: string;
  /** The post's week, Monday first: the viewer's time on each day, and its post. */
  week: WeekDay[];
  /** The viewer's record; null when logged out. */
  career: Career | null;
};

/** POST /api/run — report a finished race. */
export type RunRequest = {
  /** Permanent id of the circuit raced: any day's from 1 to today (never a later one). */
  levelId: number;
  timeMs: number;
};

export type RunResponse = {
  /** False when logged out or the run failed validation; nothing was stored. */
  accepted: boolean;
  /** True when this run beat the player's previous best on this day's circuit. */
  improved: boolean;
  /** True when the run was on this day's circuit, so the day board moved (the streak moves only for today's). */
  countsForDay: boolean;
  /** The viewer's line on this day's board. */
  me: Row | null;
  streak: Streak;
  players: number;
  top: Row[];
  /** The week's championship standings after this run. */
  week: Board;
  weekDone: number;
  /** Milliseconds until the next Daily Circuit starts (00:00 UTC), as of the response. */
  nextCircuitInMs: number;
  /** True when the viewer has opted in to showing their streak as user flair. */
  flairOn: boolean;
};

/** POST /api/flair — turn the streak flair on or off (opt-in, off by default). */
export type FlairRequest = {
  on: boolean;
};

export type FlairResponse = {
  /** Whether the streak flair is on now. */
  on: boolean;
  /** The flair text shown, when on. */
  text: string | null;
  /** Set when the change could not be made (logged out, or Reddit refused). */
  error?: string;
};

/**
 * GET /api/comment — what COMMENT would post: the viewer's time on this post's
 * circuit as one line. `line` is null (with `error`) when there is nothing to
 * post: logged out, or no time on this circuit yet.
 */
export type CommentPreview = {
  username: string | null;
  line: string | null;
  error?: string;
};

/**
 * POST /api/comment — post the viewer's time as a comment from their account.
 * Without `words` it goes as a reply under the post's pinned times thread;
 * with them, as a top-level comment (words first, the time line under them).
 */
export type CommentRequest = {
  words?: string;
};

export type CommentResponse = {
  posted: boolean;
  /** Set when nothing was posted (logged out, too soon after the last one, Reddit refused). */
  error?: string;
};

/** POST /api/join — subscribe the viewer to the post's subreddit (their tap only). */
export type JoinResponse = {
  joined: boolean;
  error?: string;
};

/** GET /api/leaderboard?board=week|day[&limit=<n>][&day=<1 to today>] */
export type LeaderboardResponse = Board & {
  day: number;
  /** How many of this week's circuits the viewer has a time on ... */
  weekDone: number;
  /** ... of how many (7: Monday to Sunday). */
  weekTotal: number;
};
