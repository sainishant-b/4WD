// Keeps the engine from drawing more often than once every MIN_FRAME_GAP_MS
// on phones (2026-11-30, the user: players saw frame drops). The engine draws
// a frame on every requestAnimationFrame, and a phone with a 120 Hz screen
// asks for one every 8.3 ms: a mid-range phone can't keep that up, so frames
// arrived late and unevenly. This wraps requestAnimationFrame before the
// engine starts and runs a callback only when the last frame was at least
// MIN_FRAME_GAP_MS ago, otherwise on the next refresh: a 120 Hz screen draws
// every other refresh (an even 60 fps), 144 Hz gives 72, and 60 / 90 Hz
// screens are not touched. The car is drawn between physics steps (car.gd), so
// any frame rate moves it smoothly.

/** Under the 11.1 ms of a 90 Hz screen, over the 8.3 ms of a 120 Hz one. */
export const MIN_FRAME_GAP_MS = 9;

type FrameWindow = {
  requestAnimationFrame(callback: FrameRequestCallback): number;
  cancelAnimationFrame(handle: number): void;
};

export function capFrameRate(win: FrameWindow, minGap = MIN_FRAME_GAP_MS): void {
  const request = win.requestAnimationFrame.bind(win);
  const cancel = win.cancelAnimationFrame.bind(win);
  const pending = new Map<number, number>(); // the handle given out -> the request now waiting
  let drawn = Number.NEGATIVE_INFINITY; // timestamp of the last refresh callbacks ran on

  win.requestAnimationFrame = (callback) => {
    let handle = 0;
    const run = (time: number): void => {
      // Several callbacks on one refresh share its timestamp: all of them run.
      if (time !== drawn && time - drawn < minGap) {
        pending.set(handle, request(run)); // too soon: the next refresh
        return;
      }
      pending.delete(handle);
      drawn = time;
      callback(time);
    };
    handle = request(run);
    pending.set(handle, handle);
    return handle;
  };
  win.cancelAnimationFrame = (handle) => {
    cancel(pending.get(handle) ?? handle);
    pending.delete(handle);
  };
}
