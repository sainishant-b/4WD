// The outline of a generated daily circuit for the post's splash, made from its
// waypoints (daily-tracks.ts) exactly the way the game makes its road
// (scripts/track_builder.gd `centerline()`): a centripetal Catmull-Rom spline
// through them, evened out to a point every 10 px, then every bend tighter
// than half the road plus BEND_MARGIN eased until the road can follow it. The
// hard days' hairpin tongues only exist as the eased bends: drawn from the raw
// spline they came out as sharp spikes the real road does not have (the user,
// 2026-11-30: "the map preview is janky"). Keep the constants in step with
// track_builder.gd.

import type { CircuitShape } from '../shared/api.ts';

const SPLINE_STEPS = 48; // spline evaluations per waypoint segment (track_builder.gd)
const LINE_SPACING = 10; // px between centre-line points while easing (SPACING there)
const BEND_MARGIN = 24; // tightest bend radius = half the road width + this
const RELAX_PASSES = 400;
const RELAX_SPREAD = 3; // neighbours either side of a tight point that also ease
const SPACING = 30; // px between the outline's points (the game's shapes use 30 too)

type P = [number, number];

function lerp(a: P, b: P, t: number): P {
  return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
}

function dist(a: P, b: P): number {
  return Math.hypot(b[0] - a[0], b[1] - a[1]);
}

/** Barry-Goldman form, knots spaced by the square root of the chord (as track_builder.gd). */
function centripetal(p0: P, p1: P, p2: P, p3: P, u: number): P {
  const t0 = 0;
  const t1 = t0 + Math.sqrt(Math.max(dist(p0, p1), 0.0001));
  const t2 = t1 + Math.sqrt(Math.max(dist(p1, p2), 0.0001));
  const t3 = t2 + Math.sqrt(Math.max(dist(p2, p3), 0.0001));
  const t = t1 + (t2 - t1) * u;
  const a1 = lerp(p0, p1, (t - t0) / (t1 - t0));
  const a2 = lerp(p1, p2, (t - t1) / (t2 - t1));
  const a3 = lerp(p2, p3, (t - t2) / (t3 - t2));
  const b1 = lerp(a1, a2, (t - t0) / (t2 - t0));
  const b2 = lerp(a2, a3, (t - t1) / (t3 - t1));
  return lerp(b1, b2, (t - t1) / (t2 - t1));
}

/** The closed spline through `pts` at `t` (0..1 = once round, each segment an equal share). */
export function splinePoint(pts: readonly P[], t: number): P {
  const n = pts.length;
  const f = (((t % 1) + 1) % 1) * n;
  const i = Math.floor(f) % n;
  const at = (k: number): P => pts[((k % n) + n) % n] as P;
  return centripetal(at(i - 1), at(i), at(i + 1), at(i + 2), f - Math.floor(f));
}

/** Evenly spaced copy of a closed polyline. */
function resample(points: readonly P[], spacing: number): P[] {
  const n = points.length;
  let total = 0;
  for (let i = 0; i < n; i++) total += dist(points[i] as P, points[(i + 1) % n] as P);
  const count = Math.max(8, Math.round(total / spacing));
  const step = total / count;
  const out: P[] = [];
  let seg = 0;
  let segStart = 0;
  let segLen = dist(points[0] as P, points[1] as P);
  for (let k = 0; k < count; k++) {
    const d = k * step;
    while (segStart + segLen < d && seg < n - 1) {
      segStart += segLen;
      seg += 1;
      segLen = dist(points[seg] as P, points[(seg + 1) % n] as P);
    }
    const w = segLen < 1e-6 ? 0 : (d - segStart) / segLen;
    out.push(lerp(points[seg] as P, points[(seg + 1) % n] as P, w));
  }
  return out;
}

/** Radius of the circle through three points (Infinity when they are in line). */
export function bendRadius(a: P, b: P, c: P): number {
  const cross = Math.abs((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]));
  if (cross < 1e-6) return Infinity;
  return (dist(a, b) * dist(b, c) * dist(c, a)) / (2 * cross);
}

/**
 * Eases every bend tighter than `minRadius` by sliding its points (and
 * RELAX_SPREAD either side) halfway toward their neighbours' midpoint, pass
 * after pass, evening the spacing out every 8th pass (track_builder.gd `_relax`).
 * Like the game's, a pass measures bends again only where a point moved in the
 * last one and touches only the moving points: the same line as measuring
 * every point every pass, in about half the time here (the game's gains more).
 */
function relax(points: readonly P[], minRadius: number): P[] {
  let pts = points.slice();
  let n = 0;
  const tight = new Set<number>();
  let mark = new Uint8Array(0); // scratch flags, all 0 between uses
  let measure: number[] = [];
  let all = true; // measure every point (first pass, after a resample)
  const tightAt = (i: number): boolean =>
    bendRadius(pts[(i - 1 + n) % n] as P, pts[i] as P, pts[(i + 1) % n] as P) < minRadius;
  for (let pass = 0; pass < RELAX_PASSES; pass++) {
    if (all) {
      n = pts.length;
      mark = new Uint8Array(n);
      tight.clear();
      for (let i = 0; i < n; i++) if (tightAt(i)) tight.add(i);
      all = false;
    } else {
      for (const i of measure) {
        if (tightAt(i)) tight.add(i);
        else tight.delete(i);
      }
    }
    if (tight.size === 0) break;
    const moving: number[] = [];
    for (const t of tight) {
      for (let k = -RELAX_SPREAD; k <= RELAX_SPREAD; k++) {
        const i = (t + k + n) % n;
        if (!mark[i]) {
          mark[i] = 1;
          moving.push(i);
        }
      }
    }
    const moved = moving.map((i): P => {
      const before = pts[(i - 1 + n) % n] as P;
      const after = pts[(i + 1) % n] as P;
      return lerp(pts[i] as P, [(before[0] + after[0]) / 2, (before[1] + after[1]) / 2], 0.5);
    });
    moving.forEach((i, m) => {
      pts[i] = moved[m] as P;
      mark[i] = 0;
    });
    if (pass % 8 === 7) {
      pts = resample(pts, LINE_SPACING);
      all = true;
      continue;
    }
    // A moved point changes its own bend and both neighbours'.
    measure = [];
    for (const i of moving) {
      for (let k = -1; k <= 1; k++) {
        const j = (i + k + n) % n;
        if (!mark[j]) {
          mark[j] = 1;
          measure.push(j);
        }
      }
    }
    for (const j of measure) mark[j] = 0;
  }
  return pts;
}

/** The game's centre line of a circuit: spline, evened out, bends eased (track_builder.gd `centerline()`). */
export function centerline(waypoints: readonly P[], roadWidth: number): P[] {
  const dense: P[] = [];
  const total = waypoints.length * SPLINE_STEPS;
  for (let i = 0; i < total; i++) dense.push(splinePoint(waypoints, i / total));
  const line = relax(resample(dense, LINE_SPACING), roadWidth / 2 + BEND_MARGIN);
  return resample(line, LINE_SPACING);
}

export type CircuitInfo = {
  id: number;
  name: string;
  laps: number;
  weekday: string;
  tier: number;
  topSpeed: number;
  roadWidth: number;
  /** Waypoints as x, y pairs. */
  waypoints: readonly number[];
};

/** The splash's outline of a circuit: points relative to its bounding box, the start line and direction. */
export function circuitShape(info: CircuitInfo): CircuitShape {
  const pts: P[] = [];
  for (let i = 0; i + 1 < info.waypoints.length; i += 2) {
    pts.push([info.waypoints[i] as number, info.waypoints[i + 1] as number]);
  }
  const line = resample(centerline(pts, info.roadWidth), SPACING);

  let minX = Infinity;
  let minY = Infinity;
  let maxX = -Infinity;
  let maxY = -Infinity;
  for (const [x, y] of line) {
    minX = Math.min(minX, x);
    minY = Math.min(minY, y);
    maxX = Math.max(maxX, x);
    maxY = Math.max(maxY, y);
  }
  // Room for the road's own width, as the game's shapes leave.
  minX -= info.roadWidth;
  minY -= info.roadWidth;
  maxX += info.roadWidth;
  maxY += info.roadWidth;

  const start = splinePoint(pts, 0);
  const ahead = splinePoint(pts, 0.002);
  const behind = splinePoint(pts, -0.002);
  const len = dist(behind, ahead) || 1;
  const points: number[] = [];
  for (const [x, y] of line) points.push(Math.round(x - minX), Math.round(y - minY));
  return {
    id: info.id,
    name: info.name,
    laps: info.laps,
    weekday: info.weekday,
    tier: info.tier,
    topSpeed: info.topSpeed,
    roadWidth: Math.round(info.roadWidth),
    width: Math.round(maxX - minX),
    height: Math.round(maxY - minY),
    start: [Math.round(start[0] - minX), Math.round(start[1] - minY)],
    startDir: [
      Math.round(((ahead[0] - behind[0]) / len) * 1000) / 1000,
      Math.round(((ahead[1] - behind[1]) / len) * 1000) / 1000,
    ],
    points,
  };
}
