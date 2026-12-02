// Expanded game view: boots the Godot web export and gives it a small bridge
// (`window.FWS`) to the Devvit server and to Reddit's own prompts (log in,
// share, and the COMMENT sheet, which is HTML so phones type into it natively).
//
// A run finished while logged out is kept on the device (PENDING_RUN_KEY):
// logging in reloads the page, and the run is posted then, so it counts.
//
// This replaces the inline <script> of Godot's default HTML shell, which
// Reddit's web view CSP would block. `Engine` comes from index.js and
// `GODOT_CONFIG` + `ENGINE_VERSION` / `GAME_VERSION` (the two caches' names)
// from godot-config.js, both loaded before this module. The engine files
// themselves come gzipped and cached through engine-files.ts.
// background-audio.ts silences the game while the page is hidden (the phone's
// home button), which the engine alone does not; frame-cap.ts keeps a phone's
// 120 Hz screen from asking the engine for 120 frames a second; key-filter.ts
// keeps a tablet's volume buttons (and other media keys) from steering the car.

import { showLoginPrompt, showShareSheet } from '@devvit/web/client';
import type { CommentPreview, CommentResponse, InitResponse } from '../shared/api.ts';
import { avatarPng } from './avatar-image.ts';
import { muteWhileHidden } from './background-audio.ts';
import { serveEngineFiles } from './engine-files.ts';
import { capFrameRate } from './frame-cap.ts';
import { watchFrameTip } from './frame-tip.ts';
import { haptic } from './haptics.ts';
import { filterGameKeys } from './key-filter.ts';

type GodotEngine = {
  startGame(overrides: { onProgress(current: number, total: number): void }): Promise<void>;
};

declare const Engine: {
  new (config: Record<string, unknown>): GodotEngine;
  getMissingFeatures(options: { threads: boolean }): string[];
};
declare const GODOT_CONFIG: Record<string, unknown>;
/** Hash of the exported engine; missing in a build made before index.wasm.gz existed. */
declare const ENGINE_VERSION: string | undefined;
declare const GAME_VERSION: string | undefined;

/** What the Godot side sees through JavaScriptBridge.get_interface("FWS"). */
type Bridge = {
  /** JSON text of GET /api/init, or "" until it arrives (or if it failed). */
  init: string;
  /**
   * Which screen to open first: "" for the normal start, or "leaderboard"
   * when the player tapped Leaderboard on the post (or ?screen=leaderboard).
   */
  screen: string;
  /**
   * Calls the Devvit server and hands the response body to `done` as text
   * ("" on any failure). Godot passes a JavaScriptBridge callback as `done`.
   */
  request(method: string, path: string, body: string, done: (text: string) => void): void;
  /**
   * A player's avatar (a URL from the server's leaderboard rows) as a small
   * square PNG in base64, or "" when it cannot be shown. See avatar-image.ts.
   */
  avatar(url: string, done: (png: string) => void): void;
  /** Reddit's log-in / sign-up prompt, for a logged-out player (the page reloads after it). */
  login(): void;
  /** Reddit's share sheet for this post with `text`; `done` gets "shared", or "" if it failed. */
  share(title: string, text: string, done: (result: string) => void): void;
  /**
   * The COMMENT sheet over the game: what will be posted, from whose account,
   * and room for the player's own words. `done` gets "posted", "cancelled" or
   * "failed". Nothing is posted unless the player confirms it there.
   */
  comment(done: (result: string) => void): void;
  /** A phone buzz of about `ms` (a crash, a boost); see haptics.ts. */
  haptic(ms: number): void;
};

declare global {
  interface Window {
    FWS: Bridge;
  }
}

function el(id: string): HTMLElement {
  const node = document.getElementById(id);
  if (!node) throw new Error(`missing #${id}`);
  return node;
}

const loader = el('loader');
const loaderText = el('loader-text');
const loaderFill = el('loader-fill');
const loaderTrack = el('loader-track');
const loaderTyre = el('loader-tyre');
const loaderWheel = el('loader-wheel');
/** The tyre's radius in CSS px (game.css .tyre is 30 px across). */
const TYRE_RADIUS = 15;

/**
 * Fills the bar to `fraction` (0..1) and rolls the tyre to its front edge,
 * turning it through the distance it moved. Styles are set through the CSSOM,
 * which Reddit's CSP allows (unlike style attributes in markup).
 */
function showProgress(fraction: number): void {
  const f = Math.min(1, Math.max(0, fraction));
  loaderFill.style.width = `${f * 100}%`;
  const x = loaderTrack.clientLeft + f * loaderTrack.clientWidth;
  loaderTyre.style.transform = `translateX(${x.toFixed(1)}px)`;
  loaderWheel.style.transform = `rotate(${((x / TYRE_RADIUS) * (180 / Math.PI)).toFixed(1)}deg)`;
}

/** The engine is running: finish the bar, then fade the loader out over the game. */
function hideLoader(): void {
  showProgress(1);
  loader.classList.add('leaving');
  setTimeout(() => loader.classList.add('done'), 400);
}

async function requestText(method: string, path: string, body: string): Promise<string> {
  try {
    const response = await fetch(path, {
      method,
      headers: body ? { 'Content-Type': 'application/json' } : undefined,
      body: body || undefined,
    });
    return response.ok ? await response.text() : '';
  } catch (error) {
    console.error(`${method} ${path} failed`, error);
    return '';
  }
}

// The splash page leaves a note here before it opens the game; read it once.
const SCREEN_KEY = 'fws-screen';
let startScreen = new URLSearchParams(location.search).get('screen') ?? '';
try {
  startScreen = startScreen || (localStorage.getItem(SCREEN_KEY) ?? '');
  localStorage.removeItem(SCREEN_KEY);
} catch {
  // Storage can be unavailable in a locked-down web view; start normally.
}

/** The viewer as /api/init describes them; null until it arrives (or if it failed). */
let viewer: InitResponse | null = null;

// A run finished while logged out, kept for after the log-in reload.
const PENDING_RUN_KEY = 'fws-pending-run';
type PendingRun = { day: number; body: string };

function keepPendingRun(body: string): void {
  if (!viewer || viewer.username) return;
  try {
    localStorage.setItem(PENDING_RUN_KEY, JSON.stringify({ day: viewer.day, body } satisfies PendingRun));
  } catch {
    // No storage here: the run just is not kept.
  }
}

/** The kept run for this post's `day` (removed as it is taken), or null. */
function takePendingRun(day: number): string | null {
  try {
    const raw = localStorage.getItem(PENDING_RUN_KEY);
    if (!raw) return null;
    const run = JSON.parse(raw) as Partial<PendingRun>;
    if (run.day !== day || typeof run.body !== 'string') return null;   // another post's run
    localStorage.removeItem(PENDING_RUN_KEY);
    return run.body;
  } catch {
    return null;
  }
}

// --- The COMMENT sheet ------------------------------------------------------
const sheet = el('comment');
const sheetForm = el('comment-form') as HTMLFormElement;
const sheetWho = el('comment-who');
const sheetWords = el('comment-words') as HTMLTextAreaElement;
const sheetLine = el('comment-line');
const sheetNote = el('comment-note');
const sheetPost = el('comment-post') as HTMLButtonElement;
const NOTE_THREAD = "Just your time goes as a reply in today's times thread.";
const NOTE_OWN = 'With your words it goes on the post as your own comment.';
let commentDone: ((result: string) => void) | null = null;

function closeComment(result: string): void {
  sheet.hidden = true;
  const done = commentDone;
  commentDone = null;
  el('canvas').focus();
  done?.(result);
}

async function openComment(done: (result: string) => void): Promise<void> {
  if (commentDone) {
    done('cancelled');   // already open
    return;
  }
  commentDone = done;
  sheetWords.value = '';
  sheetWho.textContent = 'From your Reddit account';
  sheetLine.textContent = '...';
  sheetNote.textContent = NOTE_THREAD;
  sheetPost.textContent = 'Post comment';
  sheetPost.disabled = true;
  sheet.hidden = false;
  const text = await requestText('GET', '/api/comment', '');
  if (!commentDone) return;   // cancelled meanwhile
  const preview = text ? (JSON.parse(text) as CommentPreview) : null;
  if (!preview?.line) {
    sheetLine.textContent = preview?.error ?? "Couldn't reach Reddit.";
    return;
  }
  sheetWho.textContent = `Posts from your account, u/${preview.username}`;
  sheetLine.textContent = preview.line;
  sheetPost.disabled = false;
}

sheetWords.addEventListener('input', () => {
  sheetNote.textContent = sheetWords.value.trim() ? NOTE_OWN : NOTE_THREAD;
});
sheetForm.addEventListener('submit', (event) => {
  event.preventDefault();
  sheetPost.disabled = true;
  sheetPost.textContent = 'Posting...';
  void requestText('POST', '/api/comment', JSON.stringify({ words: sheetWords.value })).then((text) => {
    const result = text ? (JSON.parse(text) as CommentResponse) : null;
    if (result?.posted) {
      closeComment('posted');
      return;
    }
    sheetNote.textContent = result?.error ?? "Couldn't reach Reddit.";
    sheetPost.textContent = 'Try again';
    sheetPost.disabled = false;
  });
});
el('comment-cancel').addEventListener('click', () => closeComment('cancelled'));
sheet.addEventListener('click', (event) => {
  if (event.target === sheet) closeComment('cancelled');   // the dimmed backdrop
});
// Keys typed here are the player's words, not the game's controls.
for (const type of ['keydown', 'keyup', 'keypress'] as const) {
  sheet.addEventListener(type, (event) => {
    event.stopPropagation();
    if (type === 'keydown' && (event as KeyboardEvent).key === 'Escape') closeComment('cancelled');
  });
}

window.FWS = {
  init: '',
  screen: startScreen,
  request(method, path, body, done) {
    if (method === 'POST' && path === '/api/run') keepPendingRun(body);
    void requestText(method, path, body).then(done);
  },
  avatar(url, done) {
    void avatarPng(url).then(done);
  },
  login() {
    if (!viewer?.username) showLoginPrompt();
  },
  share(title, text, done) {
    showShareSheet({ title, text }).then(
      () => done('shared'),
      (error: unknown) => {
        console.error('share failed', error);
        done('');
      },
    );
  },
  comment(done) {
    void openComment(done);
  },
  haptic(ms) {
    haptic(ms);
  },
};

// Fetch the daily data while the engine downloads, so the game has it on boot.
// A run kept from before a log-in is posted first, so the boards include it.
async function loadInit(): Promise<void> {
  let text = await requestText('GET', '/api/init', '');
  let init = text ? (JSON.parse(text) as InitResponse) : null;
  const pending = init?.username ? takePendingRun(init.day) : null;
  if (pending) {
    await requestText('POST', '/api/run', pending);
    const after = await requestText('GET', '/api/init', '');
    if (after) {
      text = after;
      init = JSON.parse(after) as InitResponse;
    }
  }
  viewer = init;
  window.FWS.init = text;
  if (init) loaderText.textContent = `Loading Daily Circuit #${init.day}`;
}
void loadInit();

// The wait is the tutorial: the controls as the same key caps / thumb pads the
// game's own legend shows (ui/hud_style.gd KEYBOARD_LEGEND / TOUCH_LEGEND).
// A cap is a key ("A", "W", "<", ">", "^") or, on touch, a pad drawn like the
// real one: "F" (front, red) or "R" (rear, gold), then which arm to press
// ("<>", "^" = its BOOST key). Between two caps "/" means either one. The car
// drives itself, so both lists are steering, boost and pause, key for arm.
const KEYBOARD_LEGEND: [string[], string][] = [
  [['A', 'D'], 'Front'],
  [['<', '>'], 'Rear'],
  [['W', '/', '^'], 'Boost'],
  [['ESC'], 'Pause'],
];
const TOUCH_LEGEND: [string[], string][] = [
  [['F<>'], 'Front'],
  [['R<>'], 'Rear'],
  [['F^', '/', 'R^'], 'Boost'],
];
const ARROWS: Record<string, string[]> = {
  '<': ['8,2 3,6 8,10'],
  '>': ['4,2 9,6 4,10'],
  '^': ['2,8 6,3 10,8'],
  v: ['2,4 6,9 10,4'],
};
// A 32 px pad as HudStyle.pad_icon draws it: its three keys touching, steer
// left / right side by side and BOOST across the top (x, y, width, height), the
// one(s) to press lit ('<>' both steering keys; the BOOST key lights gold).
const PAD_KEYS: Record<string, [number, number, number, number]> = {
  '^': [1, 1, 30, 9],
  '<': [1, 11, 14.5, 14],
  '>': [16.5, 11, 14.5, 14],
};
const PAD_LIT: Record<string, string[]> = { '^': ['^'], '<': ['<'], '>': ['>'], '<>': ['<', '>'] };
const SVG_NS = 'http://www.w3.org/2000/svg';

function svgShape(tag: string, attrs: Record<string, string | number>): SVGElement {
  const shape = document.createElementNS(SVG_NS, tag);
  for (const [name, value] of Object.entries(attrs)) shape.setAttribute(name, String(value));
  return shape;
}

function arrow(token: string): SVGSVGElement {
  const svg = document.createElementNS(SVG_NS, 'svg');
  svg.setAttribute('viewBox', '0 0 12 12');
  svg.setAttribute('aria-hidden', 'true');
  for (const points of ARROWS[token] ?? []) svg.append(svgShape('polygon', { points }));
  return svg;
}

function padIcon(way: string): SVGSVGElement {
  const svg = document.createElementNS(SVG_NS, 'svg');
  svg.setAttribute('viewBox', '0 0 32 27');
  svg.setAttribute('aria-hidden', 'true');
  const lit = PAD_LIT[way] ?? [];
  for (const [key, [x, y, width, height]] of Object.entries(PAD_KEYS)) {
    const idle = key === '^' ? 'key-up' : 'key-up side';
    svg.append(
      svgShape('rect', { x, y: y + 1, width, height, rx: 2, class: 'ink' }), // the lip
      svgShape('rect', {
        x,
        y,
        width,
        height,
        rx: 2,
        class: lit.includes(key) ? (key === '^' ? 'knob boost' : 'knob') : idle,
      }),
    );
  }
  return svg;
}

function cap(token: string, touch: boolean): HTMLElement {
  const node = document.createElement('span');
  if (token === '/' || token === '+') {
    node.className = 'joiner';
    node.textContent = token;
  } else if (touch) {
    node.className = `pad ${token[0] === 'F' ? 'front' : 'rear'}`;
    node.append(padIcon(token.slice(1)));
  } else {
    node.className = 'key';
    if (token in ARROWS) node.append(arrow(token));
    else node.textContent = token;
  }
  return node;
}

function buildLegend(box: HTMLElement, touch: boolean): void {
  for (const [caps, action] of touch ? TOUCH_LEGEND : KEYBOARD_LEGEND) {
    const pair = document.createElement('span');
    pair.className = 'pair';
    for (const token of caps) pair.append(cap(token, touch));
    const word = document.createElement('span');
    word.className = 'word';
    word.textContent = action;
    pair.append(word);
    box.append(pair);
  }
}

buildLegend(el('loader-hint'), matchMedia('(pointer: coarse)').matches);
watchFrameTip(el('loader-frame-tip'));

function fail(error: unknown): void {
  console.error(error);
  loader.classList.add('failed');
  loaderText.textContent =
    error instanceof Error ? error.message : 'The game could not start on this device.';
}

/**
 * Godot renders at the screen's device pixel ratio, and phones report 2.6 to
 * 3.5. Past 2 the extra pixels cost a lot of frame time for little visible
 * sharpness (the user, 2026-11-25: a low frame rate on mobile), so the page
 * reports at most MAX_PIXEL_RATIO to the engine. Text and lines stay crisp at 2.
 */
const MAX_PIXEL_RATIO = 2;

function capPixelRatio(max: number): void {
  const own = Object.getOwnPropertyDescriptor(window, 'devicePixelRatio');
  const inherited = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(window) as object, 'devicePixelRatio');
  const real = own ?? inherited;
  const read = (): number => {
    const value: unknown = real?.get ? real.get.call(window) : real?.value;
    return typeof value === 'number' && value > 0 ? value : 1;
  };
  try {
    Object.defineProperty(window, 'devicePixelRatio', {
      configurable: true,
      get: () => Math.min(max, read()),
    });
  } catch {
    // Not redefinable here: the engine renders at the full ratio.
  }
}

capPixelRatio(MAX_PIXEL_RATIO);
muteWhileHidden(window, document); // before the engine makes its AudioContext
filterGameKeys(window); // volume and media keys never reach the engine (key-filter.ts)
// Phones and tablets (a finger, not a mouse): no more than ~110 frames a
// second, so a 120 Hz screen draws an even 60 (frame-cap.ts). Desktops keep
// every refresh: they draw a race in a few milliseconds.
if (window.matchMedia?.('(pointer: coarse)').matches) capFrameRate(window);

const missing = Engine.getMissingFeatures({ threads: false });
if (missing.length > 0) {
  fail(new Error(`This browser is missing: ${missing.join(', ')}`));
} else {
  if (typeof ENGINE_VERSION === 'string') {
    serveEngineFiles(ENGINE_VERSION, typeof GAME_VERSION === 'string' ? GAME_VERSION : ENGINE_VERSION);
  }
  new Engine(GODOT_CONFIG)
    .startGame({
      onProgress(current, total) {
        if (current > 0 && total > 0) showProgress(current / total);
      },
    })
    .then(hideLoader, fail);
}
