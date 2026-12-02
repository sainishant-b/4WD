// Checks which key events reach the engine (key-filter.ts).

import assert from 'node:assert/strict';
import { test } from 'node:test';
import { filterGameKeys, isGameKey } from './key-filter.ts';

test('the game keys pass, on any layout', () => {
  for (const [code, key] of [['KeyA', 'a'], ['KeyD', 'd'], ['KeyW', 'w'], ['ArrowLeft', 'ArrowLeft'],
    ['ArrowRight', 'ArrowRight'], ['ArrowUp', 'ArrowUp'], ['Escape', 'Escape'], ['Enter', 'Enter'],
    ['KeyQ', 'a'], ['Digit1', '1'], ['Numpad1', '1'], ['NumpadEnter', 'Enter'], ['KeyR', 'R']]) {
    assert.equal(isGameKey({ code, key }), true, `${code} / ${key}`);
  }
});

test('volume buttons never do, with or without a code (Godot read them as A)', () => {
  for (const key of ['AudioVolumeUp', 'AudioVolumeDown', 'AudioVolumeMute']) {
    assert.equal(isGameKey({ code: '', key }), false, `${key} without a code`);
    assert.equal(isGameKey({ code: 'Unidentified', key }), false, `${key}, code Unidentified`);
    assert.equal(isGameKey({ code: key, key }), false, `${key} with its code`);
  }
});

test('other media keys and named keys without a code are held back too', () => {
  assert.equal(isGameKey({ code: 'MediaPlayPause', key: 'MediaPlayPause' }), false);
  assert.equal(isGameKey({ code: 'BrowserBack', key: 'BrowserBack' }), false);
  assert.equal(isGameKey({ code: '', key: 'Unidentified' }), false, 'a phone keyboard: Godot read it as U, the mute key');
  assert.equal(isGameKey({ code: '', key: 'ArrowLeft' }), false, 'Godot would read it as A');
  assert.equal(isGameKey({ code: '', key: 'a' }), true, 'a plain letter still names its key');
});

test('filterGameKeys stops a volume key before the canvas, and only that', () => {
  const listeners: Array<[string, (event: KeyboardEvent) => void, boolean]> = [];
  filterGameKeys({ addEventListener: (type, fn, capture) => listeners.push([type, fn, capture]) });
  assert.deepEqual(listeners.map(([type, , capture]) => [type, capture]),
    [['keydown', true], ['keyup', true], ['keypress', true]], 'capture listeners for every key event');
  const fire = (props: Record<string, unknown>) => {
    let stopped = false;
    let prevented = false;
    const event = { ...props, stopImmediatePropagation: () => (stopped = true), preventDefault: () => (prevented = true) };
    listeners[0]?.[1](event as unknown as KeyboardEvent);
    return { stopped, prevented };
  };
  assert.deepEqual(fire({ code: '', key: 'AudioVolumeUp', target: { tagName: 'CANVAS' } }),
    { stopped: true, prevented: false }, 'held back, and the device still changes the volume');
  assert.deepEqual(fire({ code: 'KeyA', key: 'a', target: { tagName: 'CANVAS' } }), { stopped: false, prevented: false });
  assert.deepEqual(fire({ code: '', key: 'Unidentified', target: { tagName: 'TEXTAREA' } }),
    { stopped: false, prevented: false }, 'typing a comment is left alone');
});
