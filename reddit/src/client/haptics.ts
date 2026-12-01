// The phone's buzz for the game (`FWS.haptic(ms)`, from UiFeel.buzz in
// Godot): a wall hit, the race lost, a boost (2026-12-01, the user: "add
// haptics on mobile when crashing and boosting"; Settings can turn it off).
//
// A browser with the Vibration API (Android) vibrates for `ms`; that is also
// all Godot's own web build can do. iPhones have no Vibration API, but since
// iOS 18 Safari gives a light haptic tick when a switch-style checkbox
// (`<input type="checkbox" switch>`) flips, so there a hidden one is flipped
// instead. That is best effort: older iOS, or a web view that does not pass
// it on, stays still. Desktop browsers have neither and do nothing.
//
// Flipping the switch moves the page's focus to it, which blurs the game's
// canvas; Godot takes that as the player leaving and the race paused itself on
// every boost (2026-12-01, the user, on an iPad: "the boost button brings up
// pause menu instead of boost"). So while the switch flips, the page's focus
// and blur events are held back from the game (stopped on their way down, at
// the window), and the focus goes straight back where it was.

/** What haptic() needs from the page: the navigator and somewhere to put the switch. */
export type HapticPage = {
  navigator: { vibrate?: (pattern: number) => boolean };
  document: Pick<Document, 'createElement' | 'body' | 'activeElement'>;
  window: Pick<Window, 'addEventListener' | 'removeEventListener'>;
};

const FOCUS_EVENTS = ['blur', 'focus', 'focusout', 'focusin'] as const;

const switches = new WeakMap<object, HTMLLabelElement>();

/** A buzz of about `ms` milliseconds, where the phone allows one. */
export function haptic(ms: number, page: HapticPage = { navigator, document, window }): void {
  const vibrate = page.navigator.vibrate;
  if (typeof vibrate === 'function') {
    try {
      vibrate.call(page.navigator, Math.max(1, Math.round(ms)));
    } catch {
      // A browser that refuses (no permission, no user tap yet) just stays still.
    }
    return;
  }
  const toggle = iosSwitchOf(page);
  if (toggle) flipQuietly(page, toggle);
}

/** Clicks the switch without the game hearing the focus move there and back. */
function flipQuietly(page: HapticPage, toggle: HTMLLabelElement): void {
  const focused = page.document.activeElement as HTMLElement | null;
  const holdBack = (event: Event): void => event.stopImmediatePropagation();
  for (const name of FOCUS_EVENTS) page.window.addEventListener(name, holdBack, true);
  try {
    toggle.click();
    if (focused && focused !== page.document.activeElement && typeof focused.focus === 'function') {
      focused.focus({ preventScroll: true });
    }
  } finally {
    for (const name of FOCUS_EVENTS) page.window.removeEventListener(name, holdBack, true);
  }
}

/** The hidden switch (made once per page) whose flip iOS answers with a tick. */
function iosSwitchOf(page: HapticPage): HTMLLabelElement | null {
  const made = switches.get(page.document);
  if (made) return made;
  const body = page.document.body;
  if (!body) return null;
  const label = page.document.createElement('label');
  const input = page.document.createElement('input');
  input.type = 'checkbox';
  input.setAttribute('switch', '');
  input.tabIndex = -1;
  label.setAttribute('aria-hidden', 'true');
  // Out of sight and out of the way, but not display:none (iOS skips the
  // haptic for a control that is not rendered).
  label.style.cssText =
    'position:fixed;left:-100px;top:0;width:1px;height:1px;overflow:hidden;opacity:0;pointer-events:none';
  label.appendChild(input);
  body.appendChild(label);
  switches.set(page.document, label);
  return label;
}
