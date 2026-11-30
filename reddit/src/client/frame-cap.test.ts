// Checks frame-cap.ts with a fake screen: a 120 Hz screen runs the engine's
// frames on every other refresh (60 fps), 60 and 90 Hz screens on every one,
// callbacks asked for on the same refresh all run together, and a cancelled
// request never runs, even after it has been put off to a later refresh.

import assert from 'node:assert/strict';
import { test } from 'node:test';
import { capFrameRate } from './frame-cap.ts';

/** A screen refreshing every `period` ms; `refresh()` runs one refresh. */
function fakeScreen(period: number) {
  let now = 0;
  let next = 1;
  let queue = new Map<number, FrameRequestCallback>();
  const win = {
    requestAnimationFrame(callback: FrameRequestCallback): number {
      queue.set(next, callback);
      return next++;
    },
    cancelAnimationFrame(handle: number): void {
      queue.delete(handle);
    },
  };
  const refresh = (): void => {
    now += period;
    const due = queue;
    queue = new Map();
    for (const callback of due.values()) callback(now);
  };
  return { win, refresh };
}

/** How many of `refreshes` refreshes an engine loop drew a frame on. */
function framesDrawn(period: number, refreshes: number): number {
  const { win, refresh } = fakeScreen(period);
  capFrameRate(win);
  let frames = 0;
  const loop = (): void => {
    frames++;
    win.requestAnimationFrame(loop);
  };
  win.requestAnimationFrame(loop);
  for (let i = 0; i < refreshes; i++) refresh();
  return frames;
}

test('a 120 Hz screen draws on every other refresh', () => {
  assert.equal(framesDrawn(1000 / 120, 120), 60);
});

test('a 144 Hz screen draws on every other refresh', () => {
  assert.equal(framesDrawn(1000 / 144, 144), 72);
});

test('60 and 90 Hz screens draw on every refresh', () => {
  assert.equal(framesDrawn(1000 / 60, 60), 60);
  assert.equal(framesDrawn(1000 / 90, 90), 90);
});

test('callbacks asked for on one refresh run together', () => {
  const { win, refresh } = fakeScreen(1000 / 120);
  capFrameRate(win);
  const ran: string[] = [];
  win.requestAnimationFrame(() => ran.push('a'));
  win.requestAnimationFrame(() => ran.push('b'));
  refresh();
  assert.deepEqual(ran, ['a', 'b']);
});

test('a cancelled request never runs, even once put off', () => {
  const { win, refresh } = fakeScreen(1000 / 120);
  capFrameRate(win);
  win.requestAnimationFrame(() => undefined);
  refresh(); // draws: the next request is now too soon for the next refresh
  let ran = false;
  const handle = win.requestAnimationFrame(() => {
    ran = true;
  });
  refresh(); // put off
  win.cancelAnimationFrame(handle);
  refresh();
  refresh();
  assert.equal(ran, false);
});
