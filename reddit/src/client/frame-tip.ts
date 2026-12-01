// The loading screen's "pick Desktop" tip (2026-12-01, the user: on a computer
// Reddit opens the expanded game in its phone-shaped "Mobile" frame, and the
// app cannot choose Reddit's wider "Desktop" or "Fullscreen" sizes). Shown
// only on a computer (no touchscreen, no coarse pointer) while the frame is
// taller than wide; it goes as soon as the frame is made wide. Today's Circuit
// says the same in the game (level_select.gd, Layout.computer).

/** What the tip needs to know about the page. */
export type FrameView = {
  coarsePointer: boolean;   // any pointer is a finger (a phone, a tablet)
  touchPoints: number;      // navigator.maxTouchPoints
  width: number;
  height: number;
};

/** True on a computer whose game frame is phone-shaped. */
export function suggestsDesktop(view: FrameView): boolean {
  return !view.coarsePointer && view.touchPoints === 0 && view.height > view.width;
}

/** Shows `tip` while suggestsDesktop() holds, rechecked when the frame is resized. */
export function watchFrameTip(tip: HTMLElement, page: Window = window): void {
  const update = (): void => {
    tip.hidden = !suggestsDesktop({
      coarsePointer: page.matchMedia?.('(any-pointer: coarse)').matches ?? false,
      touchPoints: page.navigator.maxTouchPoints ?? 0,
      width: page.innerWidth,
      height: page.innerHeight,
    });
  };
  update();
  page.addEventListener('resize', update);
}
