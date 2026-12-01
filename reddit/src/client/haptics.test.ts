// Checks the phone buzz (haptics.ts) with fake pages: the Vibration API is used
// where there is one, an iPhone gets its hidden switch flipped (made once), and
// nothing throws on a page that refuses or has nowhere to put the switch.

import assert from 'node:assert/strict';
import { test } from 'node:test';
import { haptic, type HapticPage } from './haptics.ts';

/** A stand-in element: records clicks, attributes and children. */
class FakeElement {
  type = '';
  tabIndex = 0;
  clicks = 0;
  readonly attributes = new Map<string, string>();
  readonly children: FakeElement[] = [];
  readonly style = { cssText: '' };
  readonly tag: string;
  constructor(tag: string) {
    this.tag = tag;
  }
  setAttribute(name: string, value: string): void {
    this.attributes.set(name, value);
  }
  appendChild(child: FakeElement): void {
    this.children.push(child);
  }
  click(): void {
    this.clicks += 1;
  }
}

/** A stand-in for the game's canvas: has focus until something takes it. */
class FakeCanvas {
  focusCalls = 0;
  focus(): void {
    this.focusCalls += 1;
    doc.activeElement = this;
  }
}

let doc: { activeElement: unknown };

function fakePage(vibrate?: (ms: number) => boolean, withBody = true) {
  const body = new FakeElement('body');
  const canvas = new FakeCanvas();
  /** Focus listeners on the window, and which are live when a click happens. */
  const listening = new Set<string>();
  const heldDuringClick: string[][] = [];
  const document = {
    body: withBody ? body : null,
    activeElement: canvas as unknown,
    createElement: (tag: string) => {
      const element = new FakeElement(tag);
      if (tag === 'label') {
        // Like Safari: clicking the label focuses its switch.
        element.click = () => {
          element.clicks += 1;
          heldDuringClick.push([...listening].sort());
          document.activeElement = element.children[0];
        };
      }
      return element;
    },
  };
  doc = document;
  const window = {
    addEventListener: (name: string, _fn: unknown, capture: boolean) => {
      if (capture) listening.add(name);
    },
    removeEventListener: (name: string, _fn: unknown, capture: boolean) => {
      if (capture) listening.delete(name);
    },
  };
  const page = { navigator: vibrate ? { vibrate } : {}, document, window };
  return { page: page as unknown as HapticPage, body, canvas, listening, heldDuringClick, document };
}

test('a phone with the Vibration API vibrates for the given time', () => {
  const asked: number[] = [];
  const { page, body } = fakePage((ms) => {
    asked.push(ms);
    return true;
  });
  haptic(60, page);
  haptic(35.4, page);
  assert.deepEqual(asked, [60, 35]);
  assert.equal(body.children.length, 0, 'no switch where vibration works');
});

test('a browser that refuses to vibrate does not throw', () => {
  const { page } = fakePage(() => {
    throw new Error('not allowed');
  });
  assert.doesNotThrow(() => haptic(60, page));
});

test('without the Vibration API (iPhone) a hidden switch is flipped, made only once', () => {
  const { page, body } = fakePage();
  haptic(60, page);
  haptic(35, page);
  assert.equal(body.children.length, 1);
  const label = body.children[0];
  assert.ok(label);
  assert.equal(label.tag, 'label');
  assert.equal(label.clicks, 2);
  const input = label.children[0];
  assert.ok(input);
  assert.equal(input.tag, 'input');
  assert.equal(input.type, 'checkbox');
  assert.ok(input.attributes.has('switch'), 'a switch-style checkbox');
  assert.equal(label.attributes.get('aria-hidden'), 'true');
  assert.ok(!label.style.cssText.includes('display:none'), 'still rendered, or iOS skips the tick');
});

test('a page with no body yet does nothing', () => {
  const { page } = fakePage(undefined, false);
  assert.doesNotThrow(() => haptic(60, page));
});

test("flipping the switch hands the focus straight back and the game hears none of it", () => {
  const { page, canvas, listening, heldDuringClick, document } = fakePage();
  haptic(60, page);
  assert.deepEqual(heldDuringClick, [['blur', 'focus', 'focusin', 'focusout']],
    'focus events are held back at the window while the switch flips');
  assert.equal(listening.size, 0, 'and let through again afterwards');
  assert.equal(document.activeElement, canvas, 'the canvas has the focus again');
  assert.equal(canvas.focusCalls, 1);
});
