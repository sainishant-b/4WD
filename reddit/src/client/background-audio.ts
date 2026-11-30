// Silences the game while its page is hidden. Godot's web audio runs in an
// AudioContext of its own, which keeps playing when the phone goes to its
// home screen with the Reddit app still open (the user, 2026-11-30: "the game
// still makes noise after i close the reddit app (press home on phone)"):
// the engine's frames stop, but its last sound goes on. So this wraps the
// page's AudioContext before the engine starts, keeps every context the
// engine makes, suspends the running ones when the page is hidden and resumes
// those (only those) when it shows again. It also tells the engine the window
// lost focus, so a race in progress pauses (Godot listens for the window's
// blur; game.gd pauses on it).

type ContextClass = new (options?: AudioContextOptions) => AudioContext;

type AudioWindow = {
  AudioContext?: ContextClass;
  webkitAudioContext?: ContextClass;
  addEventListener(type: string, listener: () => void): void;
  dispatchEvent(event: Event): boolean;
};

type AudioDocument = {
  readonly hidden: boolean;
  addEventListener(type: string, listener: () => void): void;
};

export function muteWhileHidden(win: AudioWindow, doc: AudioDocument): void {
  const Native = win.AudioContext ?? win.webkitAudioContext;
  if (!Native) return;
  const contexts = new Set<AudioContext>();
  const silenced = new Set<AudioContext>(); // suspended by us, to resume on return

  class Tracked extends Native {
    constructor(options?: AudioContextOptions) {
      super(options);
      contexts.add(this);
    }
  }
  win.AudioContext = Tracked;
  if (win.webkitAudioContext) win.webkitAudioContext = Tracked;

  let away = false;
  const hide = (): void => {
    if (away) return;
    away = true;
    for (const ctx of contexts) {
      if (ctx.state === 'running') {
        silenced.add(ctx);
        void ctx.suspend().catch(() => undefined);
      }
    }
    win.dispatchEvent(new Event('blur')); // pause a race in progress
  };
  const show = (): void => {
    if (!away) return;
    away = false;
    for (const ctx of silenced) void ctx.resume().catch(() => undefined);
    silenced.clear();
  };
  doc.addEventListener('visibilitychange', () => (doc.hidden ? hide() : show()));
  win.addEventListener('pagehide', hide);
  win.addEventListener('pageshow', () => {
    if (!doc.hidden) show();
  });
}
