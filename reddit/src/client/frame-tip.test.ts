// Checks when the loading screen suggests Reddit's "Desktop" frame (frame-tip.ts).

import assert from 'node:assert/strict';
import { test } from 'node:test';
import { suggestsDesktop, watchFrameTip } from './frame-tip.ts';

const computer = { coarsePointer: false, touchPoints: 0 };

test("a computer in Reddit's phone-shaped Mobile frame gets the tip", () => {
  assert.equal(suggestsDesktop({ ...computer, width: 390, height: 760 }), true);
});

test('a computer in a wide frame (Desktop, Fullscreen) does not', () => {
  assert.equal(suggestsDesktop({ ...computer, width: 1280, height: 720 }), false);
});

test('a phone or a tablet never does, whatever its shape', () => {
  assert.equal(suggestsDesktop({ coarsePointer: true, touchPoints: 5, width: 390, height: 760 }), false);
  assert.equal(suggestsDesktop({ coarsePointer: false, touchPoints: 5, width: 820, height: 1180 }), false,
    'an iPad with a trackpad still has a touchscreen');
});

test('the tip follows the frame when it is resized', () => {
  const listeners: Array<() => void> = [];
  const page = {
    innerWidth: 390,
    innerHeight: 760,
    navigator: { maxTouchPoints: 0 },
    matchMedia: () => ({ matches: false }),
    addEventListener: (_name: string, fn: () => void) => listeners.push(fn),
  };
  const tip = { hidden: true };
  watchFrameTip(tip as unknown as HTMLElement, page as unknown as Window);
  assert.equal(tip.hidden, false, 'shown in the Mobile frame');
  page.innerWidth = 1280;
  page.innerHeight = 720;
  for (const fn of listeners) fn();
  assert.equal(tip.hidden, true, 'gone once the player picks Desktop');
});
