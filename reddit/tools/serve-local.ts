// Local stand-in for Reddit's web view host, for checking the pages and the
// Godot build without uploading:
//
//   node tools/serve-local.ts        then open http://localhost:5180/splash.html
//
// It serves public/ under a strict Content-Security-Policy (no inline script
// or style, same-origin only) and answers /api/* with the real rules from
// src/server/daily.ts over an in-memory store. The policy is an approximation
// of Reddit's, so a clean run here is necessary, not sufficient.
//
// Avatars: some pretend players get a drawn stand-in served from this host
// (/local-avatar/<name>.svg), so the game's avatar path runs under the strict
// policy; the others show the game's initial badge.
//
// COMMENT and JOIN (social.ts) print what they would do instead of posting.
//
// FWS_CLOCK_DAYS=<n> moves this server's clock n days on (e.g. 3: a Thursday
// when today is a Monday), so the splash's week strip has past days to show.
// Each day of the week so far has a pretend post, and local_driver has times
// on some of the days before today (a gold, a finish without a medal).

import { createReadStream, existsSync, statSync } from 'node:fs';
import { createServer } from 'node:http';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
import { type AvatarLookup, avatarsFor, withAvatars } from '../src/server/avatars.ts';
import {
  askedDay,
  dayOf,
  dayPostKey,
  getInit,
  getLeaderboard,
  levelOfDay,
  medalOf,
  minTimeOf,
  submitRun,
  weekDays,
} from '../src/server/daily.ts';
import { type Flair, type FlairSink, refreshStreakFlair, setStreakFlair } from '../src/server/flair.ts';
import { MemoryStore } from '../src/server/memory-store.ts';
import { commentBody, markJoined, scoreLine, takeCommentSlot } from '../src/server/social.ts';

const publicDir = fileURLToPath(new URL('../public', import.meta.url));
const port = Number(process.env.PORT ?? 5180);
/** The pretend logged-in user. Set FWS_USER= (empty) to test logged out. */
const username = process.env.FWS_USER === undefined ? 'local_driver' : process.env.FWS_USER || null;

const CSP = [
  "default-src 'self'",
  "script-src 'self' 'wasm-unsafe-eval'",
  "style-src 'self'",
  "img-src 'self' data: blob:",
  "font-src 'self'",
  "connect-src 'self'",
  "worker-src 'self' blob:",
  "media-src 'self' blob:",
].join('; ');

const MIME: Record<string, string> = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.wasm': 'application/wasm',
  // As Devvit's uploader labels it: a plain file, no Content-Encoding (game.ts unzips it).
  '.gz': 'application/gzip',
  '.pck': 'application/octet-stream',
  '.ttf': 'font/ttf',
  '.png': 'image/png',
  '.svg': 'image/svg+xml',
};

const store = new MemoryStore();

/** Pretend user flair: kept in memory and printed, since there is no subreddit here. */
const localFlairs = new Map<string, Flair>();
const localFlair: FlairSink = {
  async read(name) {
    return localFlairs.get(name);
  },
  async show(name, text) {
    localFlairs.set(name, { text });
    console.log(`flair u/${name}: ${text}`);
  },
  async restore(name, flair) {
    if (flair) localFlairs.set(name, flair);
    else localFlairs.delete(name);
    console.log(`flair u/${name}: ${flair ? flair.text : '(none)'}`);
  },
};

// A few rivals so the boards are not empty on first load: times on each of
// this week's circuits so far (so the WEEK championship has points), one of
// them skipping every other day.
/** This server's clock: the real one, moved on FWS_CLOCK_DAYS days. */
const CLOCK_SHIFT_MS = (Number(process.env.FWS_CLOCK_DAYS) || 0) * 86_400_000;
const clock = (): number => Date.now() + CLOCK_SHIFT_MS;
const now0 = clock();
const today = dayOf(now0);
const rivals: [string, number, number][] = [
  ['apex_hunter', 36_420, 1],
  ['crabwalk', 38_930, 1],
  ['late_braker', 41_105, 2],
];
for (const [name, base, every] of rivals) {
  for (const [i, day] of weekDays(today).entries()) {
    if (day > today || i % every !== 0) continue;
    await submitRun(store, day, name, levelOfDay(day), base + i * 1_870, now0);
  }
}
for (const [i, day] of weekDays(today).entries()) {
  if (day > today) continue;
  await store.set(dayPostKey(day), `t3_local${day}`);
  // local_driver: a gold on the first day, a plain finish on the third, the others not raced.
  if (username && day < today && (i === 0 || i === 2)) {
    await submitRun(store, day, username, levelOfDay(day), i === 0 ? minTimeOf(day) * 1.9 : 120_000, now0);
  }
}

/** Pretend players with an avatar, and its colour; everyone else has none. */
const LOCAL_AVATARS: Record<string, string> = { apex_hunter: '#e15948', local_driver: '#1f9a4f' };
const localAvatar: AvatarLookup = async (name) =>
  LOCAL_AVATARS[name] ? `/local-avatar/${encodeURIComponent(name)}.svg` : undefined;
const isLocalAvatar = (url: string) => url.startsWith('/local-avatar/');

/** A tall full-body stand-in, shaped like a snoovatar image (380 x 600, head at the top). */
function avatarSvg(color: string): string {
  return `<svg xmlns="http://www.w3.org/2000/svg" width="380" height="600" viewBox="0 0 380 600">
<rect x="70" y="250" width="240" height="300" rx="60" fill="${color}"/>
<circle cx="190" cy="170" r="130" fill="#fff4dc" stroke="#0d1b55" stroke-width="12"/>
<rect x="70" y="120" width="240" height="70" rx="30" fill="${color}" stroke="#0d1b55" stroke-width="10"/>
<circle cx="150" cy="215" r="16" fill="#0d1b55"/><circle cx="230" cy="215" r="16" fill="#0d1b55"/>
</svg>`;
}

async function readBody(request: import('node:http').IncomingMessage): Promise<unknown> {
  const chunks: Buffer[] = [];
  for await (const chunk of request) chunks.push(chunk as Buffer);
  try {
    return JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}');
  } catch {
    return {};
  }
}

async function api(
  path: string,
  query: URLSearchParams,
  request: import('node:http').IncomingMessage,
): Promise<unknown> {
  const now = clock();
  const day = dayOf(now);
  if (path === '/api/init' && request.method === 'GET') {
    const init = await getInit(store, day, username, now);
    const avatars = username ? await avatarsFor(store, localAvatar, [username], isLocalAvatar) : {};
    return { ...init, avatar: username ? (avatars[username] ?? null) : null, subreddit: 'fourwd_local' };
  }
  if (path === '/api/comment') {
    if (!username) return request.method === 'GET'
      ? { username: null, line: null, error: 'Log in to Reddit to comment.' }
      : { posted: false, error: 'Log in to Reddit to comment.' };
    const init = await getInit(store, day, username, now);
    const line = init.me ? scoreLine(day, init.me, init.players, init.streak, medalOf(day, init.me.timeMs)) : null;
    if (request.method === 'GET') {
      return line ? { username, line } : { username, line: null, error: 'Finish a lap on this circuit first.' };
    }
    if (!line) return { posted: false, error: 'Finish a lap on this circuit first.' };
    if (!(await takeCommentSlot(store, username, now))) {
      return { posted: false, error: 'You just commented. Try again in a moment.' };
    }
    const body = (await readBody(request)) as { words?: unknown };
    const { text, standalone } = commentBody(body.words, line);
    console.log(`comment by u/${username} ${standalone ? 'on the post' : 'in the times thread'}:
${text}`);
    return { posted: true };
  }
  if (path === '/api/join' && request.method === 'POST') {
    if (!username) return { joined: false, error: 'Log in to Reddit to join.' };
    await markJoined(store, username);
    console.log(`u/${username} joined r/fourwd_local`);
    return { joined: true };
  }
  if (path === '/api/leaderboard' && request.method === 'GET') {
    const board = await getLeaderboard(
      store, askedDay(day, query.get('day'), day), username, query.get('board') ?? 'day', Number(query.get('limit')) || undefined,
    );
    return withAvatars(store, localAvatar, board, isLocalAvatar);
  }
  if (path === '/api/run' && request.method === 'POST') {
    const body = (await readBody(request)) as { levelId?: unknown; timeMs?: unknown };
    const result = await submitRun(store, day, username, body.levelId, body.timeMs, now);
    if (username && result.accepted && result.flairOn) {
      await refreshStreakFlair(store, localFlair, username, result.streak.current);
    }
    return result;
  }
  if (path === '/api/flair' && request.method === 'POST') {
    if (!username) return { on: false, text: null, error: 'Log in to Reddit to use flair.' };
    const body = (await readBody(request)) as { on?: unknown };
    return setStreakFlair(store, localFlair, username, body.on === true, now);
  }
  return undefined;
}

createServer(async (request, response) => {
  const url = new URL(request.url ?? '/', 'http://localhost');
  const path = url.pathname;
  response.setHeader('Content-Security-Policy', CSP);
  response.setHeader('Cache-Control', 'no-store');

  const avatarName = /^\/local-avatar\/([^/]+)\.svg$/.exec(path)?.[1];
  if (avatarName !== undefined) {
    const color = LOCAL_AVATARS[decodeURIComponent(avatarName)];
    response.writeHead(color ? 200 : 404, { 'Content-Type': MIME['.svg'] });
    response.end(color ? avatarSvg(color) : '');
    return;
  }

  if (path.startsWith('/api/')) {
    const result = await api(path, url.searchParams, request);
    response.writeHead(result === undefined ? 404 : 200, { 'Content-Type': MIME['.json'] });
    response.end(JSON.stringify(result ?? { error: 'not found' }));
    return;
  }

  const file = normalize(join(publicDir, path === '/' ? 'splash.html' : decodeURIComponent(path)));
  if (!file.startsWith(publicDir) || !existsSync(file) || !statSync(file).isFile()) {
    response.writeHead(404, { 'Content-Type': 'text/plain' });
    response.end('not found');
    return;
  }
  response.writeHead(200, {
    'Content-Type': MIME[extname(file)] ?? 'application/octet-stream',
    'Content-Length': statSync(file).size,
  });
  createReadStream(file).pipe(response);
}).listen(port, () => {
  console.log(`http://localhost:${port}/splash.html  (user: ${username ?? 'logged out'})`);
});
