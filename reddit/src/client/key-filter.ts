// Keeps keys the game has no key for from reaching the engine.
//
// Godot's web build takes a key's place on the keyboard from the event's
// `code`, and for a `code` it does not know (an empty one included) from the
// first letter of the key's NAME (platform/web/dom_keys.inc: its "printable
// ASCII" fallback reads `key[0]`, so "AudioVolumeUp" is the A key). A tablet's
// volume buttons came through that way as A, the front wheels' left key
// (2026-12-02, the user: "the car is turning using my volume buttons"). So
// these never reach the engine:
//   - a named key (more than one character) with no usable `code`;
//   - media and browser keys (volume, play, back, launch ...), whatever their
//     `code`: the game has no use for any of them.
// Nothing here calls preventDefault, so the device still does what the key is
// for (Godot's own listener blocks every key's default; a volume key now changes
// the volume again). Typing into the page's own fields (the COMMENT sheet) is
// left alone. The game side checks the same in GDScript (input_state.gd
// `is_real_key`) for its other platforms.

const NO_CODE = new Set(['', 'Unidentified']);
const MEDIA = /^(Audio|Media|Browser|Launch|Power|Sleep|WakeUp|Eject|Mic)/;

/** True for a key event the game may see. */
export function isGameKey(event: { code?: string; key?: string }): boolean {
  const code = event.code ?? '';
  const key = event.key ?? '';
  if (MEDIA.test(code) || MEDIA.test(key)) return false;
  if (NO_CODE.has(code) && key.length > 1) return false;
  return true;
}

type KeyTarget = {
  addEventListener(type: string, listener: (event: KeyboardEvent) => void, capture: boolean): void;
};

function isTyping(target: EventTarget | null): boolean {
  const node = target as { tagName?: string; isContentEditable?: boolean } | null;
  return node?.tagName === 'INPUT' || node?.tagName === 'TEXTAREA' || node?.isContentEditable === true;
}

/** Stops other keys on the way down (capture), before the engine's canvas hears them. */
export function filterGameKeys(win: KeyTarget): void {
  for (const type of ['keydown', 'keyup', 'keypress']) {
    win.addEventListener(
      type,
      (event) => {
        if (!isTyping(event.target) && !isGameKey(event)) event.stopImmediatePropagation();
      },
      true,
    );
  }
}
