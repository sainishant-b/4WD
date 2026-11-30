// The social steps after a race, each one the player's own tap and never a
// condition of play (Devvit rules, "user actions": an explicit, clearly
// labelled button; each a separate choice; nothing automated):
//
//  - COMMENT: the player's time as a comment from their account. Just the
//    time goes as a reply under the app's pinned "times thread" comment on the
//    post (Reddit's rule for generic score comments); with words of their own
//    it may stand on its own as a top-level comment.
//  - JOIN: subscribes the player to the game's subreddit.
//
// The app's own pinned comment on each day's post (the times thread) also
// recalls the day before's podium, and on a Monday last week's champions.
//
// No Devvit imports here: everything takes a `Store`, and index.ts makes the
// Reddit calls (tools/serve-local.ts fakes them).

import type { Medal, Row, Streak } from '../shared/api.ts';
import { formatTime } from '../shared/format.ts';
import { RETENTION_SECONDS, type Recap, type Store, playerKey } from './daily.ts';

/** The longest a player's own words may be (Reddit allows far more; keep it a comment, not an essay). */
export const MAX_WORDS = 500;
/** One comment per player at most this often, so a double tap never posts twice. */
export const COMMENT_COOLDOWN_SECONDS = 30;

/** The pinned times-thread comment on a Daily Circuit post. */
export const threadKey = (postId: string) => `thread:${postId}`;
const cooldownKey = (username: string) => `commented:${username}`;

export const MEDAL_EMOJI: Record<Medal, string> = { gold: '🥇', silver: '🥈', bronze: '🥉' };
const PLACES = ['🥇', '🥈', '🥉'] as const;

/**
 * The app's pinned comment on each Daily Circuit post: where plain times go,
 * then the `recap` (the day before's podium; on a Monday, last week's
 * champions), each player named as u/name.
 */
export function threadText(day: number, recap: Recap | null = null): string {
  const parts = [
    `🏁 **Daily Circuit #${day}: times thread.** Finish the lap, then tap COMMENT on the ` +
      'results card to post your time here (or reply with it yourself).',
  ];
  const line = (rows: Row[], value: (row: Row) => string): string =>
    rows.map((row, i) => `${PLACES[i] ?? `#${row.rank}`} u/${row.name} ${value(row)}`).join(' · ');
  if (recap?.podium.length) {
    parts.push(`**Yesterday's podium, Circuit #${recap.day}:** ${line(recap.podium, (row) => formatTime(row.timeMs))}`);
  }
  if (recap?.champions.length) {
    parts.push(`🏆 **Last week's championship:** ${line(recap.champions, (row) => `${row.points ?? 0} pts`)}`);
  }
  return parts.join('\n\n');
}

/** "🥈 0:41.23 on fourwd Daily Circuit #12 · #5 of 30 · 🔥 3-day streak" (🏁 without a medal). */
export function scoreLine(day: number, me: Row, players: number, streak: Streak, medal: Medal | null = null): string {
  const mark = medal ? MEDAL_EMOJI[medal] : '🏁';
  const parts = [`${mark} ${formatTime(me.timeMs)} on fourwd Daily Circuit #${day}`, `#${me.rank} of ${players}`];
  if (streak.current > 1) parts.push(`🔥 ${streak.current}-day streak`);
  return parts.join(' · ');
}

/**
 * The comment for `line` with the player's own `words` (anything that is not
 * a string counts as none). With words it is a top-level comment; without,
 * a reply in the times thread.
 */
export function commentBody(words: unknown, line: string): { text: string; standalone: boolean } {
  const own = typeof words === 'string' ? words.trim().slice(0, MAX_WORDS).trim() : '';
  return own ? { text: `${own}\n\n${line}`, standalone: true } : { text: line, standalone: false };
}

/**
 * Until Reddit approves an app, a user action by anyone but the developer is
 * posted from the app account. The comment then names its player, so the
 * words and the time are still theirs.
 */
export function attributed(text: string, username: string): string {
  return `${text}\n\n— u/${username}`;
}

/** True (and starts the cooldown) when the player may comment now. */
export async function takeCommentSlot(store: Store, username: string, nowMs: number): Promise<boolean> {
  const key = cooldownKey(username);
  const last = Number(await store.get(key));
  if (Number.isFinite(last) && last > 0 && nowMs - last < COMMENT_COOLDOWN_SECONDS * 1000) return false;
  await store.set(key, String(nowMs));
  await store.expire(key, COMMENT_COOLDOWN_SECONDS);
  return true;
}

/** Remembers that the player tapped JOIN, so the card stops offering it. */
export async function markJoined(store: Store, username: string): Promise<void> {
  await store.hSet(playerKey(username), { joined: '1' });
  await store.expire(playerKey(username), RETENTION_SECONDS);
}
