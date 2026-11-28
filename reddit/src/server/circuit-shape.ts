// The outline of a generated daily circuit for the post's splash, made from its
// waypoints (daily-tracks.ts) the way the game makes its road: a centripetal
// Catmull-Rom spline through them (scripts/track_builder.gd). The game also
// eases any bend tighter than the road can follow; at the splash's size that
// difference cannot be seen, so it is skipped here.

import type { CircuitShape } from '../shared/api.ts';

const STEPS = 24; // spline evaluations per waypoint segment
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
  const dense: P[] = [];
  const total = pts.length * STEPS;
  for (let i = 0; i < total; i++) dense.push(splinePoint(pts, i / total));
  const line = resample(dense, SPACING);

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
