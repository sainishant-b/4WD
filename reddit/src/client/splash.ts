// Inline post view: shows today's circuit (its name, and the track drawn as
// the race looks at night with a racer lapping it: the day's generated
// circuit from the server's init, or a hand-made level from tracks.ts) beside the
// steering demo, and the viewer's standing; then this week's strip (a medal or
// tick on each day raced, a past day opening its post) with the viewer's record
// beside it; then opens the game full-screen. Kept tiny so the post paints instantly in the
// feed; the 36 MB engine only downloads after the player taps Drive.

import { navigateToPost, requestExpandedMode } from '@devvit/web/client';
import type { Career, CircuitShape, InitResponse, WeekDay } from '../shared/api.ts';
import { formatDate, formatTime } from './format.ts';
import { TRACKS, type TrackShape } from './tracks.ts';

const SVG_NS = 'http://www.w3.org/2000/svg';

function el(id: string): HTMLElement {
  const node = document.getElementById(id);
  if (!node) throw new Error(`missing #${id}`);
  return node;
}

/** How long the racer takes to lap today's circuit on the splash. */
const LAP_MS = 9000;
/** The animation frame of the lapping racer, so a redraw can stop it. */
let lapFrame = 0;

/** Adds an SVG element with these attributes (attributes only: Reddit's CSP allows no inline styles). */
function shape(parent: Element, tag: string, attrs: Record<string, string | number>): SVGElement {
  const node = document.createElementNS(SVG_NS, tag);
  for (const [name, value] of Object.entries(attrs)) node.setAttribute(name, String(value));
  parent.appendChild(node);
  return node;
}

function line(svg: Element, cls: string, points: string, width: number): SVGElement {
  return shape(svg, 'polyline', { class: cls, points, 'stroke-width': width });
}

/**
 * Draws today's circuit the way the race looks at night: dark asphalt between
 * white limit lines with a faint glow, gold lane dashes and a gold start line;
 * then a racer laps it (`lapCar`).
 */
function drawTrack(svg: Element, track: TrackShape): void {
  cancelAnimationFrame(lapFrame);
  svg.replaceChildren();
  // A little wider than true scale, so the road reads at this size.
  const road = track.roadWidth * 1.5;
  const unit = track.roadWidth * 0.1; // about a pixel on the post
  svg.setAttribute('viewBox', `${-road} ${-road} ${track.width + road * 2} ${track.height + road * 2}`);
  const xs: number[] = [];
  const ys: number[] = [];
  for (let i = 0; i + 1 < track.points.length; i += 2) {
    xs.push(track.points[i] as number);
    ys.push(track.points[i + 1] as number);
  }
  if (xs.length < 3) return;
  const pairs = xs.map((x, i) => `${x},${ys[i] as number}`);
  pairs.push(pairs[0] as string); // close the loop
  const points = pairs.join(' ');
  line(svg, 'glow', points, road + unit * 22);
  line(svg, 'casing', points, road + unit * 7);
  line(svg, 'edge', points, road + unit * 4);
  line(svg, 'road', points, road);
  line(svg, 'lane', points, unit * 1.2).setAttribute('stroke-dasharray', `${unit * 7} ${unit * 9}`);
  const [sx, sy] = track.start;
  const [dx, dy] = track.startDir;
  const half = road / 2 + unit * 2;
  line(svg, 'start', `${sx - dy * half},${sy + dx * half} ${sx + dy * half},${sy - dx * half}`, unit * 5);
  lapCar(svg, xs, ys, road);
}

/** The racer, nose along +x, 60 units long: wings, tyres, body, stripe, helmet. */
function racer(parent: Element): SVGElement {
  const car = shape(parent, 'g', { class: 'racer' });
  shape(car, 'ellipse', { class: 'beam', cx: 46, cy: 0, rx: 30, ry: 17, fill: 'url(#beam)' });
  const tyres: [number, number, number, number][] = [[-25, -19, 12, 7], [-25, 12, 12, 7], [12, -18, 11, 6], [12, 12, 11, 6]];
  for (const [x, y, width, height] of tyres) shape(car, 'rect', { class: 'tyre', x, y, width, height, rx: 2 });
  shape(car, 'rect', { class: 'wing', x: -30, y: -14, width: 7, height: 28, rx: 2 });
  shape(car, 'rect', { class: 'wing', x: 24, y: -15, width: 5, height: 30, rx: 2 });
  shape(car, 'path', { class: 'body', d: 'M-24 -8Q-16 -11 -6 -10L8 -6L27 -3V3L8 6L-6 10Q-16 11 -24 8Z' });
  shape(car, 'rect', { class: 'stripe', x: -22, y: -1.5, width: 48, height: 3, rx: 1.5 });
  shape(car, 'circle', { class: 'helmet', cx: -4, cy: 0, r: 4 });
  return car;
}

/**
 * The racer laps the circuit from the start line, the way the race goes (the
 * points run in driving order): quicker on the straights, easing off for the
 * bends, a red tail-light streak behind it and its headlights ahead. Parked on
 * the start line when the viewer asks for less motion.
 */
function lapCar(svg: Element, xs: number[], ys: number[], road: number): void {
  // Resample the loop evenly, so speeds and the trail work in steps of `step`.
  const step = road * 0.2;
  const px: number[] = [];
  const py: number[] = [];
  const count = xs.length;
  for (let i = 0; i < count; i++) {
    const x0 = xs[i] as number;
    const y0 = ys[i] as number;
    const x1 = xs[(i + 1) % count] as number;
    const y1 = ys[(i + 1) % count] as number;
    const parts = Math.max(1, Math.round(Math.hypot(x1 - x0, y1 - y0) / step));
    for (let j = 0; j < parts; j++) {
      px.push(x0 + ((x1 - x0) * j) / parts);
      py.push(y0 + ((y1 - y0) * j) / parts);
    }
  }
  const n = px.length;
  const wrap = (i: number): number => ((i % n) + n) % n;
  const heading = (i: number, reach = 3): number =>
    Math.atan2(
      (py[wrap(i + reach)] as number) - (py[wrap(i - reach)] as number),
      (px[wrap(i + reach)] as number) - (px[wrap(i - reach)] as number),
    );
  const turn = (a: number, b: number): number => Math.abs(Math.atan2(Math.sin(b - a), Math.cos(b - a)));

  // Speed from how sharply the road bends here (1 = flat out), eased so the car
  // brakes into a bend and pulls out of it.
  const raw: number[] = [];
  for (let i = 0; i < n; i++) {
    const bend = turn(heading(i - 2, 2), heading(i + 2, 2)) / (4 * step); // 1 / radius
    raw.push(1 / (1 + 2.2 * bend * road));
  }
  const ease = 12;
  const speed: number[] = [];
  for (let i = 0; i < n; i++) {
    let sum = 0;
    for (let k = -ease; k <= ease; k++) sum += raw[wrap(i + k)] as number;
    speed.push(sum / (ease * 2 + 1));
  }
  const clock = [0]; // time to reach each step, in flat-out steps
  for (let i = 0; i < n; i++) clock.push((clock[i] as number) + 1 / (speed[i] as number));
  const lap = clock[n] as number;

  const defs = shape(svg, 'defs', {});
  const beam = shape(defs, 'radialGradient', { id: 'beam' });
  shape(beam, 'stop', { offset: '0%', 'stop-color': '#ffe9a8', 'stop-opacity': 0.6 });
  shape(beam, 'stop', { offset: '100%', 'stop-color': '#ffe9a8', 'stop-opacity': 0 });
  const TRAIL_PARTS = 6;
  const PART_STEPS = 5;
  const trail: SVGElement[] = [];
  for (let k = 0; k < TRAIL_PARTS; k++) {
    trail.push(
      shape(svg, 'polyline', {
        class: 'trail',
        'stroke-width': road * 0.22,
        'stroke-opacity': (0.55 * (k + 1)) / TRAIL_PARTS,
      }),
    );
  }
  const car = racer(svg);
  const scale = (road * 1.35) / 60;

  const place = (time: number): void => {
    const t = ((time % lap) + lap) % lap;
    let lo = 0;
    let hi = n;
    while (hi - lo > 1) {
      const mid = (lo + hi) >> 1;
      if ((clock[mid] as number) <= t) lo = mid;
      else hi = mid;
    }
    const f = (t - (clock[lo] as number)) / ((clock[lo + 1] as number) - (clock[lo] as number));
    const next = wrap(lo + 1);
    const x = (px[lo] as number) + ((px[next] as number) - (px[lo] as number)) * f;
    const y = (py[lo] as number) + ((py[next] as number) - (py[lo] as number)) * f;
    const angle = (heading(lo) * 180) / Math.PI;
    car.setAttribute(
      'transform',
      `translate(${x.toFixed(1)} ${y.toFixed(1)}) rotate(${angle.toFixed(1)}) scale(${scale.toFixed(3)})`,
    );
    // The streak: older parts fainter, the newest ending at the car.
    for (let k = 0; k < TRAIL_PARTS; k++) {
      const from = lo - (TRAIL_PARTS - k) * PART_STEPS;
      const points: string[] = [];
      for (let j = 0; j <= PART_STEPS; j++) {
        const i = wrap(from + j);
        points.push(`${(px[i] as number).toFixed(1)},${(py[i] as number).toFixed(1)}`);
      }
      if (k === TRAIL_PARTS - 1) points.push(`${x.toFixed(1)},${y.toFixed(1)}`);
      (trail[k] as SVGElement).setAttribute('points', points.join(' '));
    }
  };
  place(0);
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) {
    for (const part of trail) part.setAttribute('points', '');
    return;
  }
  const started = performance.now();
  const frame = (now: number): void => {
    place(((now - started) / LAP_MS) * lap);
    lapFrame = requestAnimationFrame(frame);
  };
  lapFrame = requestAnimationFrame(frame);
}

/** Today's circuit: the generated one the server sent, else a hand-made level. */
function renderToday(init: InitResponse): void {
  const track: TrackShape | CircuitShape | undefined = init.today ?? TRACKS[init.levelId];
  if (!track) return;
  drawTrack(el('track'), track);
  el('today-name').textContent = track.name;
  const weekday = track.weekday.charAt(0) + track.weekday.slice(1).toLowerCase();
  const laps = `${track.laps} lap${track.laps === 1 ? '' : 's'}`;
  el('today-detail').textContent = 'tier' in track
    ? `${weekday} · difficulty ${track.tier}/7 · ${laps}`
    : `${weekday} · ${laps} · top speed ${track.topSpeed}`;
  el('today').hidden = false;
  document.body.classList.add('has-today');
}

const WEEKDAY_NAMES: Record<string, string> = {
  MON: 'Monday', TUE: 'Tuesday', WED: 'Wednesday', THU: 'Thursday', FRI: 'Friday', SAT: 'Saturday', SUN: 'Sunday',
};

/** A small medal disc (or tick, or empty ring) for the strip and the record. */
function dot(kind: string): HTMLElement {
  const node = document.createElement('span');
  node.className = `dot ${kind}`.trim();
  node.setAttribute('aria-hidden', 'true');
  return node;
}

/**
 * One day of the strip: its weekday, then a medal disc, a tick (raced, no
 * medal) or an empty ring. A day before this post's with a post of its own is
 * a button that opens that post (its circuit, its board).
 */
function weekChip(d: WeekDay, here: number): HTMLElement {
  const opens = d.postId !== null && d.day !== here && !d.ahead;
  const chip = document.createElement(opens ? 'button' : 'div');
  const raced = d.timeMs !== null;
  chip.className = ['day', raced ? 'raced' : '', d.day === here ? 'here' : '', d.ahead ? 'ahead' : '']
    .filter(Boolean)
    .join(' ');
  const name = document.createElement('span');
  name.className = 'day-name';
  name.textContent = d.weekday;
  chip.append(name, dot(d.medal ?? (raced ? 'done' : '')));
  const what = d.timeMs === null
    ? (d.ahead ? 'still to come' : 'not raced')
    : `${formatTime(d.timeMs)}${d.medal ? `, ${d.medal}` : ''}`;
  const label = `${WEEKDAY_NAMES[d.weekday] ?? d.weekday}, Circuit #${d.day}: ${what}`;
  chip.setAttribute('aria-label', opens ? `${label}. Open its post` : label);
  chip.title = label;
  if (opens) {
    (chip as HTMLButtonElement).type = 'button';
    chip.addEventListener('click', () => {
      try {
        navigateToPost(d.postId as `t3_${string}`);
      } catch (error) {
        console.warn('cannot open that post here', error);   // tools/serve-local.ts has no Reddit
      }
    });
  }
  const item = document.createElement('li');
  item.append(chip);
  return item;
}

/** "12 raced · (gold) 5 (silver) 4 (bronze) 2 · 3 wins": only what the player has. */
function renderCareer(career: Career | null): void {
  const node = el('career');
  node.replaceChildren();
  if (!career || career.days === 0) {
    node.hidden = true;
    return;
  }
  node.append(`${career.days} raced`);
  for (const medal of ['gold', 'silver', 'bronze'] as const) {
    if (career[medal] > 0) node.append(dot(medal), String(career[medal]));
  }
  if (career.wins > 0) node.append(` · ${career.wins} win${career.wins === 1 ? '' : 's'}`);
  if (career.weeks > 0) node.append(` · ${career.weeks} week${career.weeks === 1 ? '' : 's'} won`);
  node.setAttribute(
    'aria-label',
    `Your record: ${career.days} circuits raced, ${career.gold} gold, ${career.silver} silver, ` +
      `${career.bronze} bronze, ${career.wins} days won, ${career.weeks} weeks won`,
  );
  node.hidden = false;
}

function renderWeek(init: InitResponse): void {
  if (!Array.isArray(init.week) || init.week.length !== 7) return;
  el('week-days').replaceChildren(...init.week.map((d) => weekChip(d, init.day)));
  renderCareer(init.career);
  el('week').hidden = false;
}

function render(init: InitResponse): void {
  el('eyebrow').textContent = `Daily Circuit #${init.day} · ${formatDate(init.date)}`;
  renderToday(init);
  renderWeek(init);
  el('stat-best').textContent = init.me ? formatTime(init.me.timeMs) : '--';
  el('stat-rank').textContent = init.me ? `#${init.me.rank}` : '--';
  el('stat-streak').textContent = String(init.streak.current);
  el('play').textContent = init.me ? 'Beat your time' : 'Drive';

  const drivers = `${init.players} driver${init.players === 1 ? '' : 's'}`;
  let note: string;
  if (init.players === 0) note = 'Nobody has set a time yet. Be first.';
  else if (!init.isToday) note = `${drivers} on this circuit. It no longer counts for streaks.`;
  else if (!init.username) note = `${drivers} today. Log in to appear on the board.`;
  else note = `${drivers} today.`;
  el('footnote').textContent = note;
}

async function refresh(): Promise<void> {
  try {
    const response = await fetch('/api/init');
    if (!response.ok) throw new Error(`init ${response.status}`);
    render((await response.json()) as InitResponse);
  } catch (error) {
    // The post is still playable without stats; leave the placeholders.
    console.error('could not load daily stats', error);
  }
}

/** Opens the game full-screen, optionally straight onto one of its screens. */
function openGame(event: MouseEvent, screen: string): void {
  try {
    // The game page reads and clears this on boot (see game.ts).
    if (screen) localStorage.setItem('fws-screen', screen);
    else localStorage.removeItem('fws-screen');
  } catch {
    // No storage: the game just opens on its normal first screen.
  }
  try {
    requestExpandedMode(event, 'game');
  } catch (error) {
    // No Devvit bridge (tools/serve-local.ts): open the game page directly.
    console.warn('expanded mode unavailable, navigating instead', error);
    location.href = 'game.html';
  }
}

el('play').addEventListener('click', (event) => openGame(event, ''));
el('board').addEventListener('click', (event) => openGame(event, 'leaderboard'));

// Fires when the player closes the expanded game and returns to the post.
addEventListener('focus', () => void refresh());
void refresh();
