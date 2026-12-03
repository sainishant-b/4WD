// Devvit server for fourwd.
//
//   /api/*       called by the web view (splash page and the Godot game)
//   /internal/*  called by Reddit: menu action, install and upgrade triggers,
//                the hourly daily-post cron
//
// The rules live in daily.ts (boards, streaks, players' records, the podium
// recap), flair.ts (the opt-in streak flair), avatars.ts (snoovatars on the
// boards) and social.ts (the player's own COMMENT and JOIN taps, and the
// pinned times thread); this file only wires them to Devvit.

import { serve } from '@hono/node-server';
import { context, createServer, getServerPort, reddit, redis } from '@devvit/web/server';
import type { TaskResponse } from '@devvit/web/server';
import type { TriggerResponse, UiResponse } from '@devvit/web/shared';
import { Hono } from 'hono';
import type {
  CommentPreview,
  CommentRequest,
  CommentResponse,
  FlairRequest,
  FlairResponse,
  JoinResponse,
  RunRequest,
} from '../shared/api.ts';
import { type AvatarLookup, avatarsFor, withAvatars } from './avatars.ts';
import {
  askedDay,
  dateOf,
  dayFromPostData,
  dayOf,
  dayPostKey,
  getInit,
  getLeaderboard,
  medalOf,
  postTitle,
  readPlayer,
  recapOf,
  submitRun,
  tallyDay,
} from './daily.ts';
import {
  type FlairSink,
  refreshAllStreakFlairs,
  refreshStreakFlair,
  setStreakFlair,
} from './flair.ts';
import {
  attributed,
  commentBody,
  markJoined,
  scoreLine,
  takeCommentSlot,
  threadKey,
  threadText,
} from './social.ts';

type PostId = `t3_${string}`;
type CommentId = `t1_${string}`;

const app = new Hono();

/** The streak flair, set by the app account in the subreddit the app runs in. */
function flairSink(subredditName: string): FlairSink {
  return {
    async read(username) {
      const user = await reddit.getUserByUsername(username);
      const flair = user ? await user.getUserFlairBySubreddit(subredditName) : undefined;
      if (!flair || (!flair.flairText && !flair.flairCssClass)) return undefined;
      return { text: flair.flairText ?? '', ...(flair.flairCssClass ? { cssClass: flair.flairCssClass } : {}) };
    },
    async show(username, text) {
      // Gold with dark text: the game's own colours.
      await reddit.setUserFlair({ subredditName, username, text, backgroundColor: '#ffc21a', textColor: 'dark' });
    },
    async restore(username, flair) {
      if (flair) await reddit.setUserFlair({ subredditName, username, text: flair.text, cssClass: flair.cssClass });
      else await reddit.removeUserFlair(subredditName, username);
    },
  };
}

/** A player's snoovatar URL (free for the viewer: Devvit has it in the context). */
const snoovatar: AvatarLookup = (username) => reddit.getSnoovatarUrl(username);

app.get('/api/init', async (c) => {
  const now = Date.now();
  const day = dayFromPostData(context.postData, now);
  const username = context.username ?? null;
  const [init, avatars] = await Promise.all([
    getInit(redis, day, username, now),
    username ? avatarsFor(redis, snoovatar, [username]) : Promise.resolve({} as Record<string, string>),
  ]);
  return c.json({
    ...init,
    avatar: username ? (avatars[username] ?? null) : null,
    subreddit: context.subredditName ?? '',
  });
});

// ?board=week|day  &limit=<rows, up to 50>  &day=<a day up to today; default the post's>
app.get('/api/leaderboard', async (c) => {
  const now = Date.now();
  const day = askedDay(dayFromPostData(context.postData, now), c.req.query('day'), dayOf(now));
  const limit = Number(c.req.query('limit')) || undefined;
  const board = await getLeaderboard(redis, day, context.username ?? null, c.req.query('board') ?? 'day', limit);
  return c.json(await withAvatars(redis, snoovatar, board));
});

app.post('/api/run', async (c) => {
  const now = Date.now();
  const day = dayFromPostData(context.postData, now);
  const body = await c.req.json<Partial<RunRequest>>().catch(() => ({}) as Partial<RunRequest>);
  const username = context.username ?? null;
  const result = await submitRun(redis, day, username, body.levelId, body.timeMs, now);
  if (username && result.accepted && result.flairOn) {
    try {
      await refreshStreakFlair(redis, flairSink(context.subredditName), username, result.streak.current);
    } catch (error) {
      console.error('streak flair update failed', error);   // the race still counts
    }
  }
  return c.json(result);
});

// Opt-in streak flair. { on: true } shows "🔥 n-day streak"; { on: false } puts
// back the flair the player had before.
app.post('/api/flair', async (c) => {
  const username = context.username ?? null;
  if (!username) {
    return c.json<FlairResponse>({ on: false, text: null, error: 'Log in to Reddit to use flair.' });
  }
  const body = await c.req.json<Partial<FlairRequest>>().catch(() => ({}) as Partial<FlairRequest>);
  try {
    return c.json<FlairResponse>(
      await setStreakFlair(redis, flairSink(context.subredditName), username, body.on === true, Date.now()),
    );
  } catch (error) {
    console.error('streak flair change failed', error);
    const on = (await readPlayer(redis, username)).flairOn;
    return c.json<FlairResponse>({ on, text: null, error: "Couldn't change your flair in this subreddit." });
  }
});

/**
 * The app's pinned "times thread" comment on a Daily Circuit post, made the
 * first time it is needed (new posts get it at once, in ensureDailyPost). It
 * also recalls the day before's podium (and on a Monday last week's
 * champions): the subreddit's daily moment for its fastest drivers.
 */
async function ensureTimesThread(postId: PostId, day: number): Promise<CommentId> {
  const existing = await redis.get(threadKey(postId));
  if (existing) return existing as CommentId;
  const text = threadText(day, await recapOf(redis, day));
  const comment = await reddit.submitComment({ id: postId, text, runAs: 'APP' });
  try {
    await comment.distinguish(true);   // pinned on top of the comments
  } catch (error) {
    console.error('could not pin the times thread', error);   // still a normal comment
  }
  await redis.set(threadKey(postId), comment.id);
  return comment.id;
}

/** The viewer's time on this post's circuit as one line, or why there is none. */
async function commentLine(username: string, day: number, now: number): Promise<string | null> {
  const init = await getInit(redis, day, username, now);
  return init.me ? scoreLine(day, init.me, init.players, init.streak, medalOf(day, init.me.timeMs)) : null;
}

// What COMMENT would post (the page shows it before the player confirms).
app.get('/api/comment', async (c) => {
  const username = context.username ?? null;
  if (!username) {
    return c.json<CommentPreview>({ username: null, line: null, error: 'Log in to Reddit to comment.' });
  }
  const now = Date.now();
  const line = await commentLine(username, dayFromPostData(context.postData, now), now);
  return c.json<CommentPreview>(
    line ? { username, line } : { username, line: null, error: 'Finish a lap on this circuit first.' },
  );
});

// The player's time (and their own words, if any) as a comment from their
// account. Only ever called from the confirm the page shows after a tap.
app.post('/api/comment', async (c) => {
  const username = context.username ?? null;
  const postId = context.postId as PostId | undefined;
  if (!username || !postId) {
    return c.json<CommentResponse>({ posted: false, error: 'Log in to Reddit to comment.' });
  }
  const now = Date.now();
  const day = dayFromPostData(context.postData, now);
  const body = await c.req.json<Partial<CommentRequest>>().catch(() => ({}) as Partial<CommentRequest>);
  const line = await commentLine(username, day, now);
  if (!line) return c.json<CommentResponse>({ posted: false, error: 'Finish a lap on this circuit first.' });
  if (!(await takeCommentSlot(redis, username, now))) {
    return c.json<CommentResponse>({ posted: false, error: 'You just commented. Try again in a moment.' });
  }
  const { text, standalone } = commentBody(body.words, line);
  try {
    const parent = standalone ? postId : await ensureTimesThread(postId, day);
    const comment = await reddit.submitComment({ id: parent, text, runAs: 'USER' });
    if (comment.authorName.toLowerCase() !== username.toLowerCase()) {
      await comment.edit({ text: attributed(text, username) });   // see attributed()
    }
    return c.json<CommentResponse>({ posted: true });
  } catch (error) {
    console.error('comment failed', error);
    return c.json<CommentResponse>({ posted: false, error: "Couldn't post your comment." });
  }
});

// JOIN: subscribes the player to this subreddit. Only from their tap.
app.post('/api/join', async (c) => {
  const username = context.username ?? null;
  if (!username) return c.json<JoinResponse>({ joined: false, error: 'Log in to Reddit to join.' });
  try {
    await reddit.subscribeToCurrentSubreddit();
    await markJoined(redis, username);
    return c.json<JoinResponse>({ joined: true });
  } catch (error) {
    console.error('join failed', error);
    return c.json<JoinResponse>({ joined: false, error: "Couldn't join right now." });
  }
});

/**
 * Creates the post for `day` unless one already exists. The cron job, the
 * install and upgrade triggers and the menu action can all race to call this.
 * The day before has ended by then, so its winner (and on a Monday the week's)
 * is counted in their record first (once: tallyDay remembers). Each post made
 * is logged, so a day without one shows in `devvit logs` as a gap.
 */
async function ensureDailyPost(day: number): Promise<{ id: string; created: boolean }> {
  try {
    await tallyDay(redis, day - 1);
  } catch (error) {
    console.error('counting the day before\'s winner failed', error);   // the post still goes up
  }
  const existing = await redis.get(dayPostKey(day));
  if (existing) return { id: existing, created: false };

  const post = await reddit.submitCustomPost({
    subredditName: context.subredditName,
    title: postTitle(day),
    entry: 'default',
    postData: { day },
    textFallback: {
      text: `Daily Circuit #${day} (${dateOf(day)}). Seven circuits, one for each day of the week (Monday the easiest): steer the front and rear wheels separately and set your best one-lap time.`,
    },
  });
  await redis.set(dayPostKey(day), post.id);
  console.log(`Daily Circuit #${day} posted: ${post.id}`);
  try {
    await ensureTimesThread(post.id, day);
  } catch (error) {
    console.error('times thread failed', error);   // made later, on the first COMMENT
  }
  return { id: post.id, created: true };
}

app.post('/internal/menu/post-create', async (c) => {
  try {
    const post = await ensureDailyPost(dayOf(Date.now()));
    return c.json<UiResponse>({
      showToast: post.created ? "Posted today's Daily Circuit" : "Today's Daily Circuit is already up",
      navigateTo: `https://reddit.com/r/${context.subredditName}/comments/${post.id.replace(/^t3_/, '')}`,
    });
  } catch (error) {
    console.error('post-create failed', error);
    return c.json<UiResponse>({ showToast: 'Could not create the post' }, 400);
  }
});

app.post('/internal/triggers/on-app-install', async (c) => {
  await ensureDailyPost(dayOf(Date.now()));
  return c.json<TriggerResponse>({});
});

// A new version installed: today's post goes up at once if it is missing, so
// shipping a version also puts a missed day right (2026-12-03, Daily Circuit
// #18). Devvit's own upgrade handler reschedules the cron beside this one.
app.post('/internal/triggers/on-app-upgrade', async (c) => {
  await ensureDailyPost(dayOf(Date.now()));
  return c.json<TriggerResponse>({});
});

// Every hour at a minute past (devvit.json's cron), so the day's post goes up
// at 00:01 UTC and a run that never comes or fails is made up within the hour.
// Until 2026-12-03 this ran once, at 00:00 UTC: one chance a day, on the
// boundary itself (a run a moment early finds the day before's post), and Daily
// Circuit #18 never went up.
app.post('/internal/scheduler/daily-post', async (c) => {
  await ensureDailyPost(dayOf(Date.now()));
  // A new day can end streaks: keep everyone's streak flair honest.
  try {
    await refreshAllStreakFlairs(redis, flairSink(context.subredditName), Date.now());
  } catch (error) {
    console.error('daily streak flair refresh failed', error);
  }
  return c.json<TaskResponse>({});
});

serve({ fetch: app.fetch, createServer, port: getServerPort() });
