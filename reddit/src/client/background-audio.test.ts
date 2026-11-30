// Checks background-audio.ts with a fake page: the engine's AudioContext is
// suspended when the page is hidden (the phone's home button), resumed when it
// shows again, a context the engine had not started is left alone, and the
// window is told it lost focus so a race pauses.

import assert from 'node:assert/strict';
import { test } from 'node:test';
import { muteWhileHidden } from './background-audio.ts';

class FakeContext {
  state: 'running' | 'suspended' | 'closed' = 'running';
  readonly options?: AudioContextOptions;
  constructor(options?: AudioContextOptions) {
    this.options = options;
  }
  async suspend(): Promise<void> {
    this.state = 'suspended';
  }
  async resume(): Promise<void> {
    this.state = 'running';
  }
}

function fakePage() {
  const listeners = new Map<string, Array<() => void>>();
  const on = (type: string, listener: () => void): void => {
    listeners.set(type, [...(listeners.get(type) ?? []), listener]);
  };
  const fire = (type: string): void => {
    for (const listener of listeners.get(type) ?? []) listener();
  };
  const events: string[] = [];
  const win = {
    AudioContext: FakeContext as unknown as new (options?: AudioContextOptions) => AudioContext,
    addEventListener: on,
    dispatchEvent(event: Event): boolean {
      events.push(event.type);
      return true;
    },
  };
  const doc = { hidden: false, addEventListener: on };
  return { win, doc, fire, events };
}

test('a hidden page suspends the engine audio and pauses the race; showing it resumes', async () => {
  const page = fakePage();
  muteWhileHidden(page.win, page.doc);
  const ctx = new page.win.AudioContext({ sampleRate: 44100 }) as unknown as FakeContext;
  assert.equal(ctx.options?.sampleRate, 44100, 'the engine still gets its options');

  page.doc.hidden = true;
  page.fire('visibilitychange');
  await Promise.resolve();
  assert.equal(ctx.state, 'suspended');
  assert.deepEqual(page.events, ['blur']);

  page.doc.hidden = false;
  page.fire('visibilitychange');
  await Promise.resolve();
  assert.equal(ctx.state, 'running');
});

test('a context that was not playing stays as it was', async () => {
  const page = fakePage();
  muteWhileHidden(page.win, page.doc);
  const ctx = new page.win.AudioContext() as unknown as FakeContext;
  ctx.state = 'suspended'; // never started: no tap yet
  page.doc.hidden = true;
  page.fire('visibilitychange');
  page.doc.hidden = false;
  page.fire('visibilitychange');
  await Promise.resolve();
  assert.equal(ctx.state, 'suspended');
});

test('pagehide silences once; the later visibilitychange does not repeat it', async () => {
  const page = fakePage();
  muteWhileHidden(page.win, page.doc);
  const ctx = new page.win.AudioContext() as unknown as FakeContext;
  page.fire('pagehide');
  page.doc.hidden = true;
  page.fire('visibilitychange');
  await Promise.resolve();
  assert.equal(ctx.state, 'suspended');
  assert.deepEqual(page.events, ['blur']);
  page.doc.hidden = false;
  page.fire('pageshow');
  await Promise.resolve();
  assert.equal(ctx.state, 'running');
});
