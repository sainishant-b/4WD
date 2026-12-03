# Changelog

Running history of major changes. Newest on top. See `CLAUDE.md` for when to add an entry.

## 2026-12-03

- **Earlier daily circuits can be raced from the card inside the game.** *Why:* the user: "i
  want the user to be able to play the previous maps inside the games itself instead of going to
  a difference post". The Reddit level screen's tag ("DAY n · d MON") now sits between two
  `ButtonGhost` arrows, ◀ ▶ (keys Left / Right, no cap): they step from the post's day back to
  Daily Circuit #1 (2026-11-16) and forward to today, never a future day. The title reads
  TODAY'S CIRCUIT or PAST CIRCUIT. The user picked arrows on the card over a week strip. The
  screen keeps `Game.shown_day` (0 = the post's own day; `show_day()`, `daily_day()`,
  `newest_day()`, `is_today_shown()`, `date_label()`) and `Reddit.current_day`, the newest day
  the server says exists (`/api/init` sends `currentDay`). *Server:* a run is filed under the
  day of the circuit the game sends (`runDayOf(postDay, levelId)`: 1000 + day), any day up to
  today, so the time counts on that day's board and that week's points (the user chose "count
  it"); it never touches the streak, except today's circuit raced inside an older post, which
  extends it. `/api/leaderboard` takes `&day=n` (`askedDay`, 1..today). *Screens:* the results
  card says "DAY n RANK" / "TOP 10 ON DAY n" and share says "on day d" instead of "today";
  COMMENT is hidden for a day that is not the post's own (it posts into that post's times
  thread); the leaderboard's tabs become WEEK (that day's week, "That week" in its status) and
  "DAY n" (`Leaderboard.fetch_top` adds `&day=` for a shown past day). The splash's week strip
  still opens past posts. `capture_screens.gd` adds a `-past-circuit` shot.

- **The day's Reddit post is tried every hour, not once at midnight.** *Why:* the user: "the
  game did not post todays track" (Daily Circuit #18, Thursday). The `daily-post` cron
  (`reddit/devvit.json`) ran once a day at `0 0 * * *`: one chance, on the day boundary itself.
  It was scheduled (Devvit logged "Cron task 'daily-post' scheduled." with v0.0.23 on 2026-12-02)
  and logged no error, yet no post went up, and nothing showed why: the job logged only
  failures. A run that never comes, fails, or arrives a moment before 00:00 by the server's
  clock (it would find the day before's post and make none) cost the whole day. It now runs at
  `1 * * * *`: the post goes up at 00:01 UTC, and any later run that finds it missing makes it
  (`ensureDailyPost` posts only when `daypost:{day}` is empty, so the other 23 runs do nothing).
  Each post it makes is logged ("Daily Circuit #n posted"), so a missed day shows in `devvit
  logs` as a gap. The streak-flair refresh that rides on it runs hourly too and leaves a flair
  that is already right alone. `daily.test.ts` checks the cron: every hour, clear of the
  boundary.

- **Installing or upgrading the app puts today's post up if it is missing.** *Why:* the user
  wanted Daily Circuit #18 up at once, not at the next hourly run. `devvit.json` adds an
  `onAppUpgrade` trigger (`/internal/triggers/on-app-upgrade`; Devvit's own upgrade handler,
  which reschedules the cron, runs beside it) that calls `ensureDailyPost` as the install
  trigger already did, so shipping a version also puts a missed day right. Installed as
  v0.0.25 at 11:06 IST, it posted #18 at once (`t3_1yblzad`): the day's slot was still empty, so
  the midnight run had made no post at all (not one that Reddit hid). The "posted" log moved
  into `ensureDailyPost`, so every way a post is made is logged (it shows as `[DEBUG]` in
  `devvit logs`). `daily.test.ts` also checks that `index.ts` serves every endpoint
  `devvit.json` names.

## 2026-12-02

- **A lighter road, so the tyres stand out.** *Why:* the user: a friend "is not able to
  differentiate the track from the tyres". The tyres are near-black navy (`Palette.BLACK`) and
  the asphalt was nearly as dark: 1.45:1 on the road, 1.2:1 on the strip beside each wall. The
  asphalt is now a lighter slate (`Palette.ROAD` 63699c, `ROAD_EDGE` 5c6291, `ROAD_CROWN`
  7075a4; were 2b3163 / 20254d / 353c72): the tyres are 3.4:1 on the road, 3.05:1 by the walls
  and 4:1 on the crown, and the white limit line is still 5.2-5.8:1. The splash's circuit
  (`splash.css` `--road`) and How to Play's road follow. A cream ring round each tyre was tried
  first; the user preferred the lighter road.

- **The engine's clicking found and gone; a restart button in the race; volume buttons no
  longer steer.** *Why:* the user: "the static clicking noises is still not fixed", "there
  should be a button to restart without clicking escape during the race", and "the car is
  turning using my volume buttons ... make sure only the assigned key perform actions on all
  platforms".
  - *Clicking:* recorded off the web build (Edge, its real audio output while the car revved),
    the engine jumped at every turn of its loops: 92 clicks in 14 s, every 0.25-0.5 s. A web
    build turns each WAV into the browser's buffer by running it through Godot's own resampler
    (`audio_driver_web.cpp` `register_sample`), whose history starts as silence, so the first ~4
    samples of every buffer come out near zero (the engine's wave was at -0.08 to -0.35 there),
    and Web Audio's loop replayed them every time round. Looping sounds (the engine's four
    loops, the wall scrape) now start with 10 ms of their own end (`tools/generate_sfx.py`
    `PRE_ROLL`, `with_pre_roll`), the game loops them from `loop_begin` past it
    (`engine_audio.gd`, `car_fx.gd`), and `export-godot.mjs`'s `LOOP_NATIVELY` patch gives Web
    Audio that loop (`loopStart` / `loopEnd`). Recorded again: no clicks left but the crashes'
    and other sounds' own. The volume glide (below) stays: it was right, just not the cause.
  - *Restart:* a cream chip with the retry arrow beside the pause chip (`hud.gd`
    `_restart_button`), on every device and at any time in the race, and **R** presses it (R
    mid-race did nothing before, so a stray press beside D could not throw a run away; the user
    asked for a quick restart). On a keyboard it sits where touch has its pause chip.
  - *Volume buttons:* Godot's web build names an unknown key's place on the keyboard after the
    first letter of the key's name (`dom_keys.inc`), so a tablet's volume buttons
    ("AudioVolumeUp") were the A key: front wheels left. And a key press took an iPad out of
    touch mode. Now the page holds volume, media and code-less named keys back from the engine
    (`reddit/src/client/key-filter.ts`, capture listeners; the device still changes its
    volume), and the game ignores any key event whose own key is a volume / media / browser /
    launch key (`InputState.is_real_key`): steering and boost (`_fake` keeps the place such a
    key holds down up), pause, H, every button's key (UiFeel) and the touch-mode switch
    (Layout). That also covers a laptop's media keys arriving with a letter's scan code on
    Windows. `tests/keys_test.gd` feeds such keys; `key-filter.test.ts` checks the page.

- **No more clicking over the engine on the web, and the crash grinding stops.** *Why:* the
  user: "static clicking noise with the car engine noise, why is that happening", and "after the
  crash the car still makes noise indefinetly, make stop after a sec".
  - *Clicking:* Godot's web build sets a sample's volume as an instant jump of the browser's
    gain (`SampleNodeBus.setVolume`), where its own mixer ramps it. The engine's loops change
    volume nearly every frame while revving (rev, load, the crossfade between loops), so the
    jumps made a zipper of small clicks. `reddit/tools/export-godot.mjs` now patches `index.js`
    (`GLIDE`): a sound's first volume is set at once, every later one glides there over ~12 ms
    (`setTargetAtTime`). The export stops if that code changes.
  - *Crash noise:* the wall-scrape loop and its sparks were only ever stopped from the car's
    physics step, which a game over (and the pause menu) switches off, so a scrape caught by it
    ground on forever. `car_fx.gd` `_process` now stops the sparks at once and fades the grinding
    out over `STOP_FADE` (1 s) once the car has stopped. `tests/rules_test.gd` checks it.

## 2026-12-01

- **Wall-hit sparks fire only where the car hit; U mutes; smoke colours in the palette.**
  *Why:* the user, in casual: sparks flew "in a different place as well as on the place where
  i hit". Since physics interpolation went on (2026-11-30), Godot 4.7 emits a world-space
  `CPUParticles2D` from a blend of its last two physics-step positions, whatever the node's
  own mode (`cpu_particles_2d.cpp`, `interpolated_follow`). The crash burst, moved to the new
  hit, came out at the previous hit's spot and along the line between the two. `car_fx.gd`
  `_jump_to()` now resets the emitter's interpolation when it moves to a new spot (a burst,
  a new scrape, the dormant landing ring); a scrape that carries on still glides along the
  wall. Checked on a real render: before, the burst drew at the old spot; after, nothing lit
  away from the new hit. From the audit the same day (the user asked for 2 and 3): the
  corner mute button gets key **U** (M is Menu), and it works with a dialog open, as the
  button sits above them (`UiFeel.ANYWHERE_GROUP`; `keys_test.gd` covers both); tyre smoke
  and the landing ring take their colours from `Palette.SMOKE` / `Palette.DUST`, the same
  values as before.

- **On a computer, Reddit's "Mobile" frame: a "pick Desktop" tip, and keyboard controls stay.**
  *Why:* the user: "is it possible to force the game opening in desktop mode", since Reddit on
  a computer opens the expanded game in a phone-shaped frame with a Mobile / Desktop /
  Fullscreen menu. Devvit gives an app no say over that menu (`requestExpandedMode` takes only
  the entry and a title), and the game already picks its layout from the frame's shape. So the
  loading screen (`reddit/src/client/frame-tip.ts`, tested) and Today's Circuit
  (`level_select.gd`, `Layout.computer`: no phone, no touchscreen) now say "For a wider view,
  pick Desktop in the menu at the top" while the frame is phone-shaped, gone once it is wide.
  And a mouse click no longer brings up the thumb pads in a phone-shaped window (`layout.gd`);
  only a touch does, so a computer keeps its keyboard controls there. `touch_test.gd` updated.

- **iPad fixes, a cleaner engine sound, a wider pause card and aligned screens.** *Why:* the
  user, testing on an iPad: "the boost button brings up pause menu instead of boost", "the rev
  noise also has some ticking per second and also randomly", "background air noise ... is not
  needed", "make the pause menu wider on all platform", and "examine all the UI elements and
  polish them align them".
  - *Boost paused the race:* an iPad has no Vibration API, so the buzz flips a hidden switch
    for its haptic tick, and Safari moved the page's focus to it; Godot took the canvas's blur
    as the player leaving. `reddit/src/client/haptics.ts` now holds the focus events back at
    the window while it flips and hands the focus straight back, and `game.gd` waits
    `FOCUS_GRACE` (0.2 s) before a lost focus pauses (the app going to the background still
    pauses at once). `haptics.test.ts` and `touch_test.gd` check both.
  - *Engine:* no combustion roar (the hiss) and no random wobble in the firings (a 1 s loop
    repeated it every second); every cycle alike, loops exactly 0.5 s (whole samples at 44.1
    and 48 kHz: the web build plays them at the device's rate, and a loop a fraction of a sample
    short jumped at the join), rpms 1200 / 3600 / 6000 / 8400, stored uncompressed (QOA's start
    of stream blurs a loop's first samples). `tools/generate_sfx.py`, `engine_audio.gd`.
  - *Dialogs:* their width was being set in `hud.gd`'s `_exit_tree()` (it slipped there on
    2026-11-27), so the pause and results cards were only as wide as their buttons. Now
    `Layout.dialog_width()` (520 px in landscape; in portrait the view less 16 px a side, 398
    to 480) sizes the pause, results and Settings cards alike. The pause card's buttons are
    bigger with more room between them, and the volume slider (pause and Settings,
    `HudStyle.labelled_slider()`) has a proper raised knob instead of Godot's faint dot.
  - *Level grids:* Back sits under the grid's left edge, not alone in the screen's corner.
  - `tests/capture_screens.gd` also shoots the pause card and an upright iPad's size (820 x
    1180); `docs/screenshots/` regenerated.

- **Ranked races show the time difference at each checkpoint against your last run.** *Why:*
  the user: "add the checkpoint time difference in the leaderboard play too compared to our
  last run". Only casual's 2nd and 3rd laps had it (against the race's best lap); a ranked race
  is one lap, so it never showed. A finished ranked run now saves its time at every gate
  (`save.json` `last_splits` per level id, `Game.record_result(..., splits)`), and the next
  ranked race on that map pops +/- at each gate against it (`Game.last_splits()`), the finish
  gate showing the whole run's difference. On Reddit that is the last try at today's circuit.
  `tests/rules_test.gd` checks it.

- **Phone HUD a little larger, pause and mute centred on the top bar; seamless loader stripes.**
  *Why:* the user, on a phone: the pause and volume buttons were "not aligned" and "very small
  all the ui. Increase the size by only a bit", and the loading screen's stripes had a
  mismatch. `hud.gd` `TOUCH_SCALE` 0.65 -> 0.72 and `TOUCH_BUTTON_SCALE` 0.75 -> 0.82; in
  portrait both buttons are centred on the top bar (`MuteButton.top_y`, new; they hung off
  its bottom edge). The thumb pads are unchanged. The Reddit pages' stripes
  (`game.css` `#loader::before`, `splash.css` `body::before`) now slide as a layer moved by
  `transform`, not by `background-position`, whose tile wrapped round as a visible seam.

- **A slimmer web engine: a quicker start on Reddit, same frames and look.** *Why:* the user:
  "the loading time has increased again", then yes to a smaller engine, "but it should not
  change the frames, resolution or quality of the game". The Web preset now exports with
  fourwd's own build of Godot 4.7's web template (`reddit/tools/build-engine.mjs`, `npm run
  build:engine`; written to the git-ignored `reddit/engine/web_nothreads_release.zip`, named in
  `export_presets.cfg` `custom_template/release`). It is built the way Godot's official one is
  (Emscripten 4.0.20, `production=yes`, release, no threads, thin LTO) minus what the game never
  uses: 3D, 2D navigation, the advanced GUI nodes (Tree, TextEdit, RichTextLabel, popups ...) and
  every module but GDScript, FreeType, the advanced text server, SVG, WebP, 2D physics,
  multiplayer and ENet. Nothing that draws, sounds or simulates changed.
  - Engine: `index.wasm` 37.7 -> 24.4 MB, `index.wasm.gz` 9.7 -> 6.1 MB. The game's `index.pck`
    is byte-identical.
  - On a phone stand-in (Edge, CPU slowed 4x, 20 Mbps, local server, 3 runs each): first open
    15.9 -> 13.1 s, a returning player (cached files, new tab) 13.1 -> 11.3 s; the engine is
    downloaded and compiled at 3.8 s instead of 5.6 s.
  - Same frames: CPU per race frame at 4x 24.3 ms vs 24.8 ms (4-5 runs each, within noise),
    same canvas sizes (780x1688 on a 390x844 phone at 2x, 1280x720). Same look: Today's
    Circuit on a phone and on a desktop differs from the official engine only in the drifting
    stripes, as two official runs do; every card, letter, icon and the circuit picture match
    pixel for pixel. How to Play, the menu, the leaderboard (avatars), Settings and a race up to
    RESTART run with no console errors.
  - `export-godot.mjs` stops with how to build it if the preset's engine is missing; its two
    patches (audio batching, native loops) still match. The rest of the wait (~9 s on the
    stand-in) is the engine starting the game, not the download.

- **Why loading got slower after uploads (docs only, no code change).** *Why:* the user: "the
  loading time has increased again". Nothing in the loader changed, and the engine's hash
  (`ENGINE_VERSION`) is still Godot 4.7's template wasm. The cause is Reddit's hosting: each app
  version is served from its own web address (`{slug}-{location}-{version}-webview.devvit.net`,
  per Devvit's protos), and the browser's Cache API belongs to one address. So the first open
  after every upload (0.0.14, 0.0.15 today) downloads the whole engine and game (~11 MB) again;
  later opens of that version are cached. The 2026-11-30 split of the engine and game caches
  was only checked on the local server (one address) and saves nothing on Reddit. Corrected in
  CLAUDE.md, both READMEs, `engine-files.ts` and `export-godot.mjs`. Only a smaller engine
  makes that first open faster.

- **Swap front and rear, vibration on a boost, a softer click, a quiet countdown.** *Why:* the
  user: "add a settings options to flip front and rear controls a/d for rear right/left for
  front wheels likewise on mobile", "add a low volume satisfying clicking noise when a button is
  clicked", "add haptics on mobile when crashing and boosting, add settings option to toggle
  it", "dont rev the engine during the race countdown, restore it as it was in earlier version".
  - *Settings* (main menu) gains two switch rows, drawn like the results card's flair switch:
    **Swap front and rear steering** (key F) and **Vibrate on a crash or boost** (key V), saved
    in save.json's settings (`swap_axles` off, `vibration` on by default).
  - *Swap:* `InputState` reads A / D as the rear and Left / Right as the front; the pads trade
    over (`touch_controls.gd` `_apply_axles()`: the right pad becomes the red FRONT pad, the left
    the gold REAR, a pad's colour following its axle); the race HUD's key legend and How to
    Play's key caps show the swapped keys (`HudStyle.axle_key()`). Default unchanged.
  - *Haptics:* a 30 ms buzz when a boost fires and on a boost pad, beside the wall hit's 60 ms
    and the lost race's 180 ms; none with Vibration off (`UiFeel.buzz`). Inside a Reddit post it
    goes through the page (`FWS.haptic`, `reddit/src/client/haptics.ts`): the Vibration API
    where there is one (Android), else, best effort, an iPhone's haptic tick (iOS 18 ticks when
    a switch-style checkbox flips, so a hidden one is flipped). Godot alone cannot reach an
    iPhone's haptics.
  - *Click:* `audio/ui_click.wav` is now a soft "tock" (a band-passed noise snap, a small
    falling thump and a faint ring, 40 ms; it was a 1.75 kHz tone, more beep than click),
    played at -12 dB (was -6) as the button goes down rather than on release, its pitch varied
    a few percent.
  - *Countdown:* the engine is silent until GO again (`engine_audio.gd` lost `idling` and
    `blip()`, `game.gd` no longer calls them), as before 2026-11-30.
  - Tests: `touch_test.gd` (swapped pads and keys, the legend's keys), `rules_test.gd` (silent
    countdown, engine on at GO), `keys_test.gd` (F and V on the switches), `leaderboard_test.gd`
    (a buzz asks the page; none with Vibration off), `haptics.test.ts` (4).

- **How to Play: SKIP ALL, and never forced on a player who has finished a map.** *Why:* the
  user: "there should be skip all button for the tutorial and it should not come up if we
  completed atleast one game, remember whether the user has completed a map".
  - *SKIP ALL* sits between BACK and NEXT on every card but the last (where LET'S DRIVE / GOT
    IT does the same): marks the cards seen and carries on as the last card would, straight to
    the race when it stood in front of one. Key S. The three buttons now share the card's
    width (portrait text 16 px, as on the level screen's ghost buttons), and the gold button
    takes SKIP ALL's room on the last card.
  - *A finished map is remembered.* save.json keeps `completed_map`, set by every finished
    race, ranked or casual (`record_result`, `record_casual`); a save from before it counts any
    level record, since only a finish writes one. `Game.start_level()` forces How to Play only
    while the cards are unseen **and** no map is finished (`Game.has_completed_a_map()`).
  - *On Reddit the server's memory counts too* (`Reddit.has_raced`, from `/api/init`: a best
    streak, a circuit in the player's record, or a time on this post). A web view's own
    storage can be lost (another device, cleared data, a new app origin), and the server's
    record follows the logged-in player.
  - Tests: `rules_test.gd` (SKIP ALL on the first card, not on the last, straight to the race;
    no forced cards after a finished map or with a server record), `keys_test.gd` (S on SKIP
    ALL's cap), `leaderboard_test.gd` (`has_raced` from the init's streak or career).

- **The engine hums on without a break on Reddit.** *Why:* the user: "the car revv is still not
  smooth its like it break everysecond instead of a smooth noise". The loops themselves are
  seamless (each seam is no bigger than a normal step between samples). Godot's web build
  doesn't use Web Audio's own looping: a looping sample played to its end, then the page's main
  thread heard "ended" and started a new copy. That left a gap each time round (the engine's
  loops are ~1 s), longer when a frame kept the main thread busy. The new copy also played at
  the normal pitch until the game next moved it. `reddit/tools/export-godot.mjs` now patches
  `index.js` (`LOOP_NATIVELY`): a forward-looping sample sets its source's own `loop` (the whole
  buffer, as Godot's restart did; seamless, on the audio thread), and every new source takes the
  current pitch. The wall scrape loops the same way. Like the worklet's patch it must match
  exactly, or the export stops. Desktop and Android were never affected: Godot's own mixer loops
  them.

## 2026-11-30

- **The hackathon gaps: believable times, a daily podium, the week on the post, medals in a
  record.** *Why:* the user asked what was still missing for the hackathon and what games like
  this usually have, then "do everything except ghost car". Reddit-y is the weakest of the four
  judging criteria, and any time over 5 s was accepted, so one made-up request could top
  every board.
  - *Believable times only.* The server turns away a time under half the circuit's gold
    (`FLOOR_OF_GOLD` in `reddit/src/server/daily.ts`; gold is the bot's lap +10%, and no
    driver averages twice the bot's speed). `tools/daily_tracks.gd` now writes each day's medal
    times into `daily-tracks.ts` (`[tier, speed, road, gold, silver, bronze, waypoints]`);
    `--merge <empty dir> --onto-bank` rewrote it from the bank, `daily_tracks.json` unchanged.
  - *A player's record.* Each player now has circuits raced, their best medal on each
    (gold / silver / bronze, as the game awards them), days won (first when the day ended) and
    weeks won (the WEEK championship). Counted from today: wins at the next day's post
    (`tallyDay`, once a day), medals on each run.
  - *Yesterday's podium.* The pinned times-thread comment on each new day's post now recalls the
    day before's top three (u/name and time) and, on a Monday, last week's championship top
    three (`social.ts` `threadText`, `daily.ts` `recapOf`).
  - *This week on the post.* Under the stats the splash shows the post's week, Monday to
    Sunday: a medal disc or a tick on each day raced, this post's day ringed in gold, the days
    to come faded; a past day opens its post (`navigateToPost`), so a missed circuit is a tap
    away (it still scores WEEK points). The record ("12 raced, 5 gold, 4 silver ... 1 win")
    sits beside the label. It fits the 512 px post down to 320 px wide, and hides below 420 px.
  - *Medals in what players post.* SHARE now reads "🥈 I drove fourwd Daily Circuit #14 in
    0:41.23, #5 of 30 today. Can you beat it?" (`hud.gd` `share_text()`), and COMMENT's line
    leads with the medal too (🏁 without one).
  - *The BOOST key on phones.* The user: it "does not change immediately after pressing, it
    stays the same until the boost is empty". It stayed gold through the 1 s burn. Now it
    empties the moment a boost fires: a faded key whose bright gold drains as the boost burns,
    then the paler refill (`touch_controls.gd` `_boost_key`).
  - Tests: `daily.test.ts` +6 (the floor, medals, the record, wins and weeks counted once, the
    recap, the week strip), `social.test.ts` +1 (the recap's text) and the medal line;
    `leaderboard_test.gd` checks SHARE leads with the medal. `tools/serve-local.ts` gets
    pretend posts for the week, a few of local_driver's times and `FWS_CLOCK_DAYS` (moves its
    clock on, so the strip has past days).
- **Smooth on every screen, lighter on phones.** *Why:* the user: "some users are still
  reporting frame rate drop in desktop and mobile". Measured the Reddit page in Edge: on this
  laptop a race was ~4.6 ms of work a frame, but with the CPU slowed 4x (a mid-range phone) the
  frames ran 16 ms at the median and 33 ms at the 90th percentile, and two things were wrong
  beyond raw speed:
  - *Judder on fast screens.* Physics runs 60 times a second and the camera turns with the
    car, so on a 90 / 120 / 144 Hz screen (most new phones, gaming monitors) the whole view
    moved in uneven steps (at 144 Hz, 84 of every 144 frames did not move at all), which reads
    as dropped frames. Physics interpolation is now on (`project.godot`, jitter fix 0) for the
    car and its camera only (`Car.tscn`): the engine draws them between steps. The menus, the
    HUD and the car's own animated parts move in `_process` and stay unsmoothed (the root is
    switched off in `game_data.gd`; `car.gd` `_unsmoothed()`). The physics is unchanged, so
    times and the leaderboard are too. New `tests/smooth_test.gd` drives the race at 144 fps
    and checks the view moves every frame by an even amount.
  - *120 Hz phones.* The engine drew on every refresh, so a 120 Hz phone was asked for a frame
    every 8.3 ms. On phones and tablets the page now runs the engine at most once per 9 ms
    (`reddit/src/client/frame-cap.ts`, tested): 120 Hz gives an even 60, 144 gives 72, and 60 /
    90 Hz screens are untouched. Desktops keep every refresh.
  - *The audio mixer on the main thread.* In a web build without threads Godot's mixer answers
    the audio worklet after every 128 samples (~375 times a second), ~9% of a throttled main
    thread, though every sound here is a Web Audio sample the mixer skips (it only ever mixed
    silence). `export-godot.mjs` patches the worklet to ask in batches of half its buffer (it
    stops the export if Godot's worklet changes). The engine's four loops now play only while
    heard (at most two) and set their volume / pitch only when they move, since every playing
    sound also posts its position to the page. Audio went from ~11% to ~4% of the main thread.
  - *Draw calls.* The start lights (23 draw calls) and the speedometer's value arc (5) are one
    `VectorMesh` each (new `stroke_colors()`, a line whose colour runs along it), the tip and
    its glint are textured rects, and a boost pad is 4 draw calls instead of 13 (plate, chevrons
    lit by a small shader, outlines, glow; nothing runs per frame in script). A portrait race at
    the start went from 130 draw calls to 73.
  - *A freeze at GO.* The readouts and GO! waited at alpha 0, which the renderer skips, so their
    shaders and text were first prepared on the GO frame: ~45 ms natively, several times that
    on a phone. They now wait at an unseen alpha (`hud.gd` `UNSEEN`), drawn but invisible.
  Result at 4x throttle: ~69-76 fps instead of ~57, the 90th-percentile frame 15-16 ms instead
  of 33, ~7.7 ms of engine work a frame instead of 10.
- **Fewer draw calls on phones.** *Why:* the user: "the frame is dropping on phone". Measured a
  portrait touch race under ANGLE (the browser's WebGL path): 234 draw calls a frame, ~78 of
  them the car's body (each polygon one, each antialiased outline more), ~40 the mini map's
  gate dots, ~20 the speedometer's dial and ~25 the thumb pads. New `ui/vector_mesh.gd`
  (`VectorMesh`) builds many flat shapes into one vertex-coloured mesh with feathered edges:
  the car's body and suspension arms, the speedometer's dial, the mini map's road and car arrow
  and the whole of both pads are now one draw call each, and the gate dots are batched discs.
  Same look; 234 -> 95 draw calls.
- **A real-sounding engine.** *Why:* the user: "add a real car noise for acceleration and
  revving" (it was three detuned sawtooth waves pitched with speed, a synth buzz).
  `tools/generate_sfx.py` now models a racing V8: each cylinder's firing a short pulse with a
  real crankshaft's slightly uneven timing (the burble), rung through exhaust resonances and a
  pipe echo, with combustion roar, gear whine and soft saturation, made at four steady rpms
  (`audio/engine_0..3.wav`, seamless loops; `engine.wav` is gone). `engine_audio.gd` plays all
  four and crossfades the two either side of the engine's rpm, each pitched to it, so none is
  stretched far (one clip over the whole range sounds like a chipmunk). It is louder pulling
  away or boosting and backs off when a bend scrubs speed; through the countdown it idles and
  revs on each start light (`game.gd` sets `idling` and calls `blip()`), and pausing mutes it.
- **Silent in the background on phones.** *Why:* the user: "the game still makes noise after i
  close the reddit app (press home on phone)". The engine's frames stop in a hidden page but
  its web audio played on. `reddit/src/client/background-audio.ts` wraps the page's
  `AudioContext` before the engine starts, suspends the engine's when the page is hidden (or
  `pagehide`) and resumes it on return, and sends the window a blur so a race in progress
  pauses (tested in `background-audio.test.ts`).
- **The leaderboard's arrows work.** *Why:* the user: "These buttons to shift to different days
  are not working, polish the UI". On desktop the < > beside WEEK / TODAY were key-cap pictures
  (Left / Right), not buttons. They are real buttons now (they step to the board before /
  after, and take Left / Right), and the boards are tabs: the shown one gold, the other cream
  (it used to be the pressed, darker one). A phone shows the same row (the < Board > stepper
  stays for the seven level boards off Reddit). `UiFeel.bind_key()` takes `show_cap = false`
  for a button that shows its own key.
- **Bigger thumb pads: three touching keys, no ring.** *Why:* the user: "make the buttons on
  mobile bigger, remove the circle and make them so big that they touch each other, two buttons
  left right and one on top of them". Each pad (`touch_controls.gd`) is now a 184 x 152 block:
  steer left and steer right side by side (90 x 86 each, twice the old 46 px arms) and BOOST
  across the top of both, 4 px apart so their INK rims meet; no ring and no dead hub. A finger
  presses the key under it (`pressed_at()`, `key_rect()`); off the pad it counts as the nearest
  key, the seam under BOOST presses BOOST and the key below (like the old diagonals), the seam
  between the steering keys neither. Idle steering keys are washed with the pad's colour and the
  FRONT / REAR chip takes it, since the coloured ring is gone. `HudStyle.pad_icon()` (How to
  Play) and the Reddit loader's `padIcon` (`game.ts`, `game.css`) draw the same three keys;
  `touch_test.gd` aims at the keys.
- **Faster start on Reddit.** *Why:* the user: "the loading time has increased by a lot". Three
  causes, three fixes. (1) The browser kept the engine and the game in one cache named by a hash
  of both, so every upload made every returning player download the 10 MB engine again; now
  `index.wasm.gz` is cached under the engine's own hash (`ENGINE_VERSION`) and `index.pck` under
  the game's (`GAME_VERSION`), so an update costs ~1 MB (`engine-files.ts`, `export-godot.mjs`).
  (2) The level screen and How to Play `preload`ed `game.gd` only for the wall-hit limit, which
  pulled the whole race and its car into Today's Circuit (~0.4 s natively, more in a browser);
  the limit is now `Game.MAX_WALL_TOUCHES`. (3) Easing a twisty circuit's bends
  (`TrackBuilder._relax`) took ~300 ms natively for Today's Circuit's picture; it now
  re-measures only where points moved (checked identical on all 7 levels, the multiplayer
  track and 735 daily circuits; 237 s -> 35 s for all of them, ~7x faster), and `centerline()` keeps its last results, so the race reuses it.
- **The splash's circuit picture matches the road.** *Why:* the user: "the map preview is
  janky". `circuit-shape.ts` drew the raw spline through the waypoints and skipped the game's
  bend easing, so the hard days' hairpin tongues came out as sharp spikes that are not on the
  real road. It now makes the game's own centre line (same spline, spacing and easing; within
  0.01 px of the game's on most days), cached per day on the server; a test checks the hard
  days have no bend tighter than half the road.
- **Harder Mondays.** *Why:* the user: "the monday maps, today's is very easy" (they were wide,
  wavy ovals). Tier 1 in `tools/daily_tracks.gd` now has a broad sweep and one shallow hairpin
  tongue on 10 points (it keeps the widest road and the slowest car, so it is still the week's
  easiest), and all 105 Monday circuits were made again with the new `--tier 1` and merged into
  the bank with `--merge --onto-bank` (the other days are untouched). `BOARD_TAG` is now
  `daily2`, so times from the old Monday circuits don't mix in (this resets the test boards).

## 2026-11-29

- **A keyboard key for every button.** *Why:* the user asked for "keyboard shortcuts on desktop
  to interact with menu restart, continue and everything else". `UiFeel.bind_key()` gives a
  button its keys (read in `_shortcut_input`, so before the race's Esc / P pause) and sticks a
  small key cap on its top-right corner, which takes no room and hides on touch; a key press
  dips and clicks the button like a mouse would. Enter = the gold button (Play, DRIVE, Next or
  Leaderboard, NEXT), Esc = back / close / resume, R = retry / restart / refresh, M = menu,
  letters for the rest (C, L, H, S, Q, E / M / H), 1-7 the level cards, Left / Right the
  leaderboard's boards and How to Play's cards. Open dialogs (`UiFeel.MODAL_GROUP`: Pause,
  Results, Settings) shadow the keys behind them. The stuck car's R moved from `game.gd` onto
  its RESTART button; R mid-race still does nothing else (it sits next to D). Reddit's SHARE /
  COMMENT / JOIN / LOG IN / flair take no key: they act as the player, so only a click counts.
  New `tests/keys_test.gd` walks every screen with real key presses. Also: Esc on How to Play
  no longer errors when the screen leaves the tree at once (headless), and UiFeel no longer
  logs a `get_meta` error on each button release.
- **How to Play: step-through cards, compulsory before the first race.** *Why:* the user asked
  for "a clickable panel where it is compulsory before starting the race for the first time so
  it shows what each button does", plus a tip "to use both front and back to take a tighter
  turn" and that "turning will reduce speed"; they picked step-through cards. `instructions.gd`
  is rewritten: seven cards (FRONT, REAR, SPIN TURN, SIDEWAYS, BOOST, TIPS, RULES), NEXT or a
  tap on the card for the next one, BACK, progress dots, Right / Enter / Left / Esc on a
  keyboard. Each control card has a little car doing the move on a night road (posed from a
  clock every frame, only node transforms change), the pads or keys and two or three words;
  TIPS shows a car slowing round a hairpin with front + rear turned opposite ways. On every
  device `Game.start_level()` now sends a player who has not seen it there first
  (`race_after_instructions`), and the last card's LET'S DRIVE starts that race; the desktop
  first-launch redirect in `main_menu.gd` is gone. rules_test checks the gate.
- **A bare start, and a smaller HUD on phones.** *Why:* the user: "the screen is very crowded
  during the start, only keep the map timer and start signal, remove best lap and
  instructions", and "reduce the size of components on mobile like timer and map and
  speedometer". Through the countdown only the timer bar, mini map and start lights show; the
  wall hits, speedometer and boost meter fade in on GO (`hud.gd` `_readouts`). The BEST / BEST
  LAP panel is gone from the race (the user chose that over hiding it only at the start: a
  one-lap race made both the same number; the split delta and the results card remain), and so
  is the newcomer's SPIN TURN / SIDEWAYS hint (`Game.is_newcomer()` removed). On touch the
  readouts are drawn at 0.65 (was 0.8) with no text under 9 px; the pause, mute and RESTART
  buttons and the wall-hit banner keep 0.75. touch_test checks the bare countdown and the
  readouts coming in on GO.
## 2026-11-27

- **Casual: EASY / MEDIUM / HARD car speed.** *Why:* the user wanted more challenge through car
  speed, "easy/medium/hard", possibly with scaled points; after weighing it (three speeds would
  split the boards, and a points multiplier pushes everyone to one speed) they chose casual only
  "for now, no board". A SPEED row on the casual screen (`level_select.gd`) picks it, saved in
  `save.json`; MEDIUM is each map's own speed, EASY 0.8x, HARD 1.25x. `car.gd` `scale_speed()`
  scales the top speed, drive, boost and pad pushes up and the drag down by the factor, so the
  car still takes ~3.3 s to reach 90% of its cruise; the grip stays, so a faster car slides
  sooner. The cards show the speed's top speed and bests (kept per speed; the old casual times
  stay MEDIUM's), and the race HUD says "LEVEL 3 · HARD". Ranked races never change. The lap
  bot laps all seven maps cleanly at every speed (Level 1: 43 / 34 / 27 s; Level 7: 59 / 48 /
  39 s). The daily generator's bot and the screenshot script pin MEDIUM. Tests: handling (each
  speed's cruise and time to it), rules (factors, keys, a HARD casual race).

- **A new circuit every day, never repeated, in seven difficulty tiers.** *Why:* the user asked
  whether other daily games have a new map every day and how to do it without Claude, then:
  "make the generator in such a way that it makes tracks in seven different difficulty level for
  each day in increasing order, no repeats". Daily Content is a quarter of the judging, and the
  seven hand-made maps came back every week.
  - `tools/daily_tracks.gd` (new) generates them ahead of time: 735 days from Daily Circuit #1 (to
    November 2028), 105 of each tier, into `data/daily_tracks.json` (the game's; the export
    presets now include `data/*.json`) and `reddit/src/server/daily-tracks.ts` (the server's).
    A day's tier is its weekday, Monday 1 to Sunday 7: the road width, top speed and drive of
    the hand-made level of that weekday, a lap length band (7-8.2k px on Mondays up to
    10.2-12k on Sundays), and features: a broad sweep into the infield, hairpin tongues dug in
    toward the middle, runs of esses. The loop is points round an ellipse at jittered angles
    with a wavering radius (it cannot cross itself), scaled to the band, started on its
    straightest stretch. A candidate is kept only if it passes the geometry checks of
    `tests/track_test.gd` (with 60 px of grass between two parts of the road), has room for a
    boost pad, and a bot driver (the earlier lap bot: pure pursuit on the front, a rear swing
    when the bend needs more) laps it with no wall hit; the bot's lap sets its medals (gold
    +10%, silver +40%, bronze +80%, as the hand-made levels). Bot laps run about 30-50 s, Monday to
    Sunday. Seeds are fixed per day, so a rerun gives the same circuits. Four ranges ran at once
    in ~7 minutes.
  - The game (`game_data.gd`): the day's circuit loads into `DAILY_SLOT` (slot 7, after the seven
    levels, so everything that takes a slot works on it) with id 1000 + day, named "Circuit
    #n". Today's Circuit reads "THURSDAY · DIFFICULTY 4/7". Daily finishes count toward no
    longer being a newcomer. Desktop and Android keep the seven-level ladder; Casual keeps the
    seven hand-made maps.
  - The server (`daily.ts`): `levelOfDay` is 1000 + day (past the bank, the hand-made level of
    the weekday), a run counts only on the post's day's circuit, `/api/init` sends the day's
    outline for the splash (`circuit-shape.ts`, the game's spline in TypeScript), and the board
    tag is `daily` (fresh boards). The splash shows "Friday · difficulty 5/7 · 1 lap".
  - **WEEK championship replaces OVERALL and the level boards** (the user asked how other daily
    games rank, then picked it): each day's top 10 score 25-18-15-12-10-8-6-4-2-1, Monday to
    Sunday, most points first, more wins then the name breaking ties, starting again each
    Monday; worked out from the day boards when read. The Reddit boards are WEEK and TODAY; rows
    show "43 PTS". (Other daily games: Trackmania's Track of the Day gives points by final
    place; Reddit's Stack Shooter has daily and weekly boards; Sudoku Sprint builds its
    all-time standings from daily results.)
  - Tests: `track_test.gd` checks the bank (every day, the weekday's tier, no repeats) and the
    full geometry on a sample (the first week, then every 50th day); `leaderboard_test.gd` loads
    day 2's circuit, the WEEK board, and races the daily slot; `daily.test.ts` rewritten (the
    tiers, no repeats, the fallback, the splash outline, only the day's circuit counts, the WEEK
    points, ties, the Monday reset). Screenshots regenerated.

## 2026-11-26

- **Smoother on desktop: a race frame in the browser went from ~28 ms to ~6 ms.** *Why:* the user:
  "the game is lagging for me on desktop, just the framerate". Measured in Edge at this laptop's
  size (2843x1522 canvas, 175% scaling, AMD Radeon 780M): menus ran at 300+ fps but a race at
  ~33 fps, with ~28 ms of each frame spent waiting on the browser's GPU process, and the same at
  a third of the resolution, so the pixels were not the cost. The cost was redrawing: every
  polygon a `_draw()` makes (`draw_colored_polygon`, `draw_circle`, an antialiased line or
  polyline, a StyleBoxFlat) is a vertex buffer the renderer creates again on each redraw, and
  through WebGL (ANGLE, Direct3D) that is slow. The car (~50 shapes), the mini map (the whole
  circuit), the speedometer, every boost pad (on screen or not) and the 18 speed lines were
  redrawn every frame. Now nothing in a race rebuilds polygons per frame:
  - `car_look.gd`: the body is drawn once (again only if `braking` changes), each wheel is its
    own node turned by `rotation` (only its tread bars, plain rects, redraw), and the flame is
    drawn once at full length and stretched with `scale`.
  - `minimap.gd`: the map is drawn when the track, its size or the next gate changes; the car
    arrow and the pulsing gate marker are child nodes moved, turned and scaled.
  - `speedometer.gd`: the dial is drawn on a resize; the value arc is drawn once at full sweep
    and a small shader (`ARC_SHADER`) hides the part past the speed; the glowing tip moves.
  - `boost_pad.gd`: drawn once; the light runs through the chevrons by colouring their fills
    (`self_modulate`).
  - `car_fx.gd`: the speed lines are rects of one soft-sided texture, turned with
    `draw_set_transform` (rects batch into one draw call and build no buffers).
  The look is unchanged: the regenerated screenshots are pixel-identical apart from the random
  sparks and speed lines. Under Godot's own ANGLE driver (`--rendering-driver opengl3_angle`,
  which reproduces the browser's cost natively) a desktop race frame went 15.5 ms -> 5.8 ms; in
  Edge 28 ms -> 6 ms (33 -> ~160 fps uncapped). Phones gain the same way.

## 2026-11-25

- **Reddit next steps on the results card: SHARE, COMMENT, JOIN, and LOG IN when logged out.**
  *Why:* the user asked for a pass over Reddit's hackathon rules and guides "to see what we have
  missed". The hackathon page asks for a results card with "a meaningful next step", naming "a
  place to comment, or a subreddit subscription prompt", and gives bonus points for comments; the
  logged-out guide says to offer log-in on the results screen. The user chose to let players add
  their own words to a comment, and to add JOIN.
  - **COMMENT** opens a sheet on the page (`reddit/public/game.html`, `src/client/game.ts`; HTML,
    so a phone types into it natively) showing the exact line that will be posted
    ("🏁 0:41.23 on fourwd Daily Circuit #12 · #5 of 30 · 🔥 3-day streak"), from whose account,
    and an optional box for the player's own words. Nothing posts until they confirm. Following
    Devvit's rules for acting as a user, just the time goes as a reply under the app's pinned
    **times thread** comment (made on every new daily post), and words of their own make it a
    top-level comment. It posts with `runAs: 'USER'`; until Reddit approves the app, it posts
    user actions from the app account, so the server then adds "— u/name". One comment per player
    per 30 s (`src/server/social.ts`).
  - **JOIN r/<sub>** subscribes the player (`subscribeToCurrentSubreddit`) and is not offered
    again (`joined` on the player record). **SHARE** opens Reddit's share sheet with the time and
    place. Each is a separate tap that does only what its label says, never needed to play.
  - **LOG IN TO RANK** (logged out) opens Reddit's log-in. The run just raced is kept on the
    device and posted after the log-in reloads the page, so it counts.
  - `devvit.json`: `permissions.reddit` gets `scope: "user"` and `asUser: [SUBMIT_COMMENT,
    SUBSCRIBE_TO_SUBREDDIT]`. New routes `GET/POST /api/comment`, `POST /api/join`; `/api/init`
    adds `joined` and `subreddit`.
- **Direct launch:** a `_direct_launch` entrypoint (`game.html`), so Reddit's Daily Games,
  Featured and Category lists open straight into the game instead of the post preview.
- **A newcomer sees the two moves at the start.** *Why:* the hackathon guide asks for "contextual
  hints rather than overwhelming wall-of-text instructions", and on Reddit a first race skips How
  to Play. Until a player has finished two levels (`Game.is_newcomer()`, read from the save), a
  small card under the car shows SPIN TURN and SIDEWAYS as pads (or keys) through the countdown
  and 3 s after GO.
- **Leaving mid-race pauses it.** Switching apps or tabs, or clicking outside the game, during a
  race opens the pause card (`game.gd` `_notification`), so the self-driving car is not left to hit
  walls. `Game.auto_pause`; the screenshot script turns it off.
- **Checklist fix:** a private demo subreddit now needs `devvit-dev-bot` installed so Reddit's
  admins can join (the rules name it); `docs/TODO.md` and `docs/DEVPOST.md` said
  `dr-admin-approve`.
- Tests: `touch_test.gd` +4 (the moves hint for newcomers only; leaving mid-race pauses, not with
  `auto_pause` off), `leaderboard_test.gd` +7 (SHARE, COMMENT only opening the page's sheet, JOIN,
  LOG IN, what a logged-out card offers); run it with `--fixed-fps 60` (the rank roll is timed). New
  `reddit/src/server/social.test.ts` (6: the line, thread vs own words, attribution, cooldown,
  JOIN remembered).
- **Smoother on phones: ~6x fewer draw calls, a capped render resolution.** *Why:* the user: "the
  frame is less on mobile". A portrait race drew ~1,640 draw calls a frame (measured with
  `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME`), ~1,390 of them the track's static
  decoration: every antialiased `draw_circle` / `draw_line` is its own draw call (a polygon,
  plus a line for the smooth edge), and one big custom-drawn node submits all its commands
  every frame however little is on screen. The ground grid is now plain rects and the lamps,
  tyre stacks, crowd, distant lights and gantry lamps are discs from one soft-edged texture
  (`HudStyle.disc()` / `draw_disc()` / `draw_disc_line()`), which the renderer batches: ~1,640
  -> ~275 draw calls, primitives 172k -> 51k, the look unchanged. The car's tread bars are rects
  now (they batch with the tyres), and the pads redraw only when something on them changes. On
  Reddit the page reports a device pixel ratio of at most 2 to the engine (`game.ts`
  `MAX_PIXEL_RATIO`), so a 3x phone renders 2.25x fewer pixels; text and lines stay crisp.
- **No lag between a press and the car.** *Why:* the user felt a delay after pressing the pads
  on a phone. A press used to reach the car two frames late: the pads published in `_process`
  after `InputState` had already merged that frame, and the car read the merge on the frame
  after. Now the pads publish the moment a finger moves, and `InputState` merges again in
  `_physics_process` (it runs ahead of the car), so the car steers on the very next physics
  step. `touch_test` checks it.
- **Bigger pads, higher up.** *Why:* the user: "make the buttons bigger", "position the pads a
  bit higher up so it is easier to press". Pads radius 76 -> 86, arms 38 -> 46 px with bigger
  chevrons, `REACH` 150, and they sit `BOTTOM_MARGIN` (64 px) above the bottom edge. On a
  portrait phone the speedometer drops into the gap under them with the boost bar beneath it
  (its BOOST caption goes; the pads' BOOST arms name it), and the split delta moves above the
  pads.
- **The car drives itself; the same controls on every device.** *Why:* the user found mobile
  too hard with only two thumbs, and wanted "the experience ... the same on desktop and mobile
  so the leaderboard is actually fair": remove brake, drift and reverse, offer a restart when
  the car is stuck, keep a boost button on each side that "will give one boost for one
  stretch", and make the car slower.
  - **Auto-gas** (`car.gd`): full throttle from GO. No brake, no handbrake, no reverse (the
    pedal code, `brake_force` and the handbrake grip / traction / lock went). Skids now come
    only from sliding.
  - **One boost a press**: W or Up, or the BOOST arm on top of either pad, fires one burst
    (`boost_time` 1 s of `boost_accel` past the top speed) when the meter is full; the meter
    burns down with it and refills over `boost_recharge` (5 s). Holding never fires a second
    one. The pads' BOOST arms show it: gold = ready, bright while it burns, filling while it
    recharges (`InputState.boost_charge` / `boost_active`).
  - **The keyboard mirrors the pads**: A / D front, Left / Right rear, W / Up boost (one per
    side, like the pads), Esc pause. S, Space, Shift and C do nothing any more. Each pad lost
    its down arm; its top arm is BOOST. Legends, pad icons, How to Play (a new "AUTO GAS - JUST
    STEER" line) and the Reddit loader all follow.
  - **Stuck -> RESTART**: crawling under 30 px/s for 3 s (`game.gd` `STUCK_SPEED` /
    `STUCK_TIME`) brings up a gold RESTART button under the car (R on a keyboard); it goes again
    once the car moves.
  - **15% slower**: every level's `max_speed` / `accel_force` and `boost_accel` x0.85, `drag` /
    0.85, so the cruise drops (Level 1: 268 -> 227 px/s) and still takes as long to reach.
  - **Medals re-set** from a bot that only steers (the rear counter-steering in tight bends):
    34.4 / 33.2 / 34.4 / 41.9 / 43.5 / 45.9 / 48.1 s with no wall hit on any level, no brakes
    needed. **Reddit boards start fresh** (`BOARD_TAG` `grip` -> `auto`). Local records in
    `save.json` stay.
- **The thumb pads are fixed buttons, not joysticks.** *Why:* the user: the pads "still work as
  joysticks", they wanted buttons that "stay at a place" and are pressed. The day before, a pad
  still re-centred under the thumb and read how far it had moved; now both D-pads sit still in
  the bottom corners and a finger presses the arm it is on, read from the pad's own centre
  (`touch_controls.gd` `pressed_at()`): on an arm = that arm, between two arms = both (up-left =
  gas with the wheels left), on the hub = nothing, and sliding round the pad changes the arms
  like a real D-pad. A touch takes the nearest pad within `REACH` (130 px) and keeps it until it
  lifts. Up and the side arms each own 65 deg, down only 55 deg, so a press on a side arm never
  drifts the car. Boost = up on both pads (no "far up" any more). The pads lost the thumb dot;
  the FRONT / REAR chips stay up while held.
- **Bigger pads, smaller race HUD on touch.** *Why:* the user: "make the buttons a bit bigger
  and the rest of the UI elements smaller", the panels hid too much of the track. The pads grew
  from radius 62 to 76 (arms 38 px). On a touchscreen `hud.gd` draws every readout at
  `TOUCH_SCALE` (0.8): `_layout()` sets `_s` and `_box()` / `_span()` / `_font()` scale by it, so
  the top bar, best / wall-hit cards, mini map, speedometer and boost bar all shrink together
  (the keyboard layouts keep full size). The mute button in the corner shrinks with them
  (`MuteButton.size_scale`, reset to 1 when the race scene leaves) so it still fits the bar.

## 2026-11-24

- **The thumb pads read like D-pads.** *Why:* the user found steering on the analog pads hard on
  a phone, tried a mockup of two layouts and picked D-pads with forgiving zones ("implement
  it"). Same gestures as before, now digital like the keyboard (`touch_controls.gd`): past a
  small zone round where the thumb landed, sideways is full lock (`STEER_AT`, ~17 px, like A / D)
  and up is full throttle (`UP_AT`, ~15 px, like W), each on its own axis, so a thumb up and to
  the side gets gas and steering together with no corner to aim for. Down (drift, both = brake)
  still needs a longer pull and boost a push most of the way up, so neither happens by
  accident. The analog curve (`STEER_CURVE`) is gone. Each pad is drawn as a D-pad: four arms
  round a hub, the pressed ones lit in the pad's colour (gold on a boost, red on the brakes,
  orange on a drift) and a faint dot under the thumb. The pad icons (How to Play, the legend,
  the Reddit loader) became small D-pads with the arm to press lit.
- **The car's tyres roll.** *Why:* the user: "the wheels are still not spinning in the
  gameplay" (the first pass had only done the post splash's demo car). `car_look.gd` draws tread
  bars that run toward the nose with the distance driven (`roll`, fed by `car.gd`), at an
  eighth of true speed so they read as rolling rather than flicker.
- **The engine note climbs in one go.** *Why:* the user: the revving was "like a manual car where
  the speed drops and the sound changes", and they wanted "one continuous acceleration instead
  of changing gears". The pitch followed the speed exactly, so every corner's scrub (since the
  steering fix) or steering wobble dipped it. `engine_audio.gd` now drives pitch and volume from
  a rev that follows the speed up quickly but, with the throttle held, sinks only slowly (off
  the throttle a little faster). Full rev is at the cruising speed instead of the boost cap, so
  the note uses its whole range (it topped out at 1.29x before, 1.8x now); a boost pushes it a
  little past.
- **A new post splash, with a racer lapping today's circuit.** *Why:* the user: "can we make this
  better this is the post thumbnail, can we also have some animation playing here?", then "can
  you make the wheels spin". The 512 px post now leads with one hero card: a dark night-circuit
  "screen" with today's track drawn as the race looks (asphalt between white limit lines, a
  faint glow, gold lane dashes, the gold start line) and a small open-wheel racer lapping it
  (`splash.ts lapCar`): quicker on the straights, easing off for the bends, headlights ahead
  and a red tail-light streak behind. The steering demo sits on the same screen as the new
  racer (front tyres ringed red, rear gold, like the thumb pads), its tyres rolling (tread bars
  running toward the nose) while they steer, with OPPOSITE / PIVOT and SAME WAY / CRAB under
  it. The circuit's name and facts sit under the screen; Drive and Leaderboard share a row. In
  a taller view the column centres instead of the screen growing. Under reduced motion the
  racer parks on the start line and the demo holds the pivot.

## 2026-11-23

- **Polish pass: small, smooth animations and sounds.** *Why:* the user asked for a more
  professional feel ("loading animations, pop ups when you get your best times, when you are in
  the leaderboard ... a tire spinning on the loading bar"), picked items 1, 2, 3, 4, 6, 8, 9, 11,
  12, 13 and 15 from a list, and asked to keep it "minimal in taste and smooth and high
  resolution". Everything is drawn as vectors (SVG on the Reddit pages, `_draw` in Godot):
  - **Loading bar tyre** (Reddit `game.html` / `game.css` / `game.ts`): a small tyre rolls along
    the front of the fill, turning through the distance it moves; the loader then fades out
    over the game instead of vanishing.
  - **Screen transitions:** new `Transition` autoload (`scripts/transition.gd`). Every
    `Game.goto_*` / `start_level` slides a curtain of the menus' cobalt stripes (in step with
    the backdrop's, `HudStyle.stripe_shift()`) across behind a thin gold edge, swaps the scene
    while covered and slides it off. The game starts covered and opens once its first screen
    settles, so it picks up from the Reddit loader. Headless runs (tests) switch at once.
  - **Splash car** (`splash.ts lapCar`): a gold dot with a short trail laps today's circuit
    on the post's thumbnail; still on the start line under reduced motion.
  - **Start lights** (`hud.gd`): three lamps on a dark bar light red with the 3-2-1 beeps and
    all go green on GO, with GO! punching in underneath; the 3-2-1 numbers are gone.
  - **Wall hits:** the newest WALL HITS pip swells with a red ring spreading off it, and on a
    phone every crash gives a short buzz (a longer one on game over), via `UiFeel.buzz`
    (Android export now asks for the vibrate permission).
  - **NEW BEST sticker:** a gold tilted sticker lands on the corner of the results card's
    times ("NEW BEST -1.24s") with a two-note chime; a better medal than before makes the medal
    disc pop. On Reddit the server's answer brings the sticker (the best counts across devices
    there), replacing the old NEW BEST chip.
  - **Rank plate** (Reddit): the plate pops in and its number rolls down to your place (from
    your old place, else from the back of the field); the top ten say TOP 10 TODAY, first place
    FASTEST TODAY, and an UP n chip shows a climb. `Reddit.day_rank` / `streak` keep the
    before-values (`Leaderboard.run_recorded` now carries `prev_rank` and `prev_streak`).
  - **Streak chip:** a small drawn flame, and it pops in when the run grew the streak.
  - **Leaderboard screen:** rows fade in one after another; your own row glides into view and
    glows twice.
  - **Button feel:** new `UiFeel` autoload (`scripts/ui_feel.gd`): every button presses in a
    little and springs back, and clicks; a new screen's buttons fade in top to bottom.
  - **Interface sounds** (`tools/generate_sfx.py`): `ui_click`, `ui_whoosh` (the curtain),
    `ui_pop` (pop-ups) and `best` (the new-best chime).
  The rest of the list (finish-line slow motion, buzz on boost pads and medals, the results
  card building up, the level unlock moment, a ghost car) is in `docs/TODO.md` for later.

- **Steering fix: no more oversteer.** *Why:* the user: "the car over steers, the wheels are not
  coming back to 0 degrees fast enough". Measured first: the wheels did straighten in 0.1 s, but
  the car spun on for 0.4-0.6 s after letting go (a 0.2 s tap of full lock turned it 11 deg while
  held and 21-26 deg MORE after), and a held turn sped the car up (Level 1: 266 -> 427 px/s in a
  second of full lock) because `traction` reset the sideways speed without taking it off the
  forward speed. Four changes in `car.gd`:
  1. the wheels turn back toward straight at `steer_return` 14 rad/s (in: still 6), straight in
     0.05 s;
  2. `yaw_hold` (20/s) eases the spin toward what the wheels ask, so the car stops turning
     ~0.15 s after they straighten (off on the handbrake, so a drift still swings);
  3. `traction` now turns the velocity without changing its size, and each tyre's side force is
     square to its wheel (a steered axle scrubs a little speed): a turn never adds speed;
  4. the lock shrinks to `high_speed_lock` by the CRUISING speed (`cruise_speed()`), not
     `max_speed` (now only reached on a boost), eased in (`lock_factor()`), so a car slowed for a
     hairpin keeps most of its lock. The handbrake gets the full lock at any speed.
  Now a tap turns the car ~6 deg more after letting go and the spin stops in 0.13-0.15 s. A
  handbrake drift turns as far as before but scrubs off about half the speed. Every lap is
  slower (the bot: 27.9-41.9 s -> 30.6-46.9 s, no wall hits in all seven), so the medals were
  re-set from it and the Reddit boards moved to a new key tag (`grip:`, the level boards too)
  so the faster old times never mix in. New `tests/handling_test.gd` checks the settle.

- **The backdrop stripes move.** *Why:* the user: "make the background lines moving like an
  animation and apply it to all pages". `HudStyle.add_backdrop` now adds a `Backdrop` control
  that redraws each frame with the stripes drifting right at 24 px/s (`STRIPE_SPEED`). Their
  place comes from the clock, so they carry on without a jump from one menu screen to the
  next. The Reddit splash and loading screen move theirs the same way (CSS `stripes-drift`,
  off under `prefers-reduced-motion`).
- **Stunt ramps removed.** *Why:* the user: "remove the car flipping board". Gone from every
  track, with `stunt_ramp.gd`, `car.gd` `launch` / the flight along the centre line /
  `stunt_landed`, the Look's flip / spin / roll, the HUD callout and the trick sound. The boost
  pads stay. The dormant obstacle ramps' hop (`car.gd` `jump`) still works (grows the car, drops
  collision, take-off and landing sounds). Medals re-set from a bot lap without the ramps
  (27.9 to 41.9 s; the level ids stay 17-23, nothing about the roads changed).
- **No checkpoint numbers on the road.** *Why:* the user: "Remove checkpoint numbers". The
  gate's Label is gone from `Checkpoint.tscn` and `checkpoint.gd`; the gold next gate, the HUD
  arrow and the mini map still show where to go.

## 2026-11-22

- **Boost pads and stunt ramps.** *Why:* the user: "make it look cool and fun... points where the
  track speeds the car with arrow marks or your car spins a loop". Each track dict now lists
  `boost_pads` (lap fractions) and `stunt_ramps` ([fraction, trick]); `track_builder.gd` lays
  them at the start of the longer straights (two pads and one ramp per level, two ramps on
  Level 6). A **boost pad** (`scripts/boost_pad.gd`: gold chevrons pulsing forward on a dark
  plate) kicks the car +70 px/s and pushes it hard for 0.9 s (`car.gd` `hit_boost_pad`). A
  **stunt ramp** (`scripts/stunt_ramp.gd`: a red-and-white hazard-striped kicker with a gold lip)
  spans the road; at its lip the car takes off (`car.gd` `launch`) for 0.55-1 s, plays its
  trick (a FRONT FLIP, a 360 SPIN or a BARREL ROLL), lands with a short push and the HUD shouts
  the trick (`hud.gd` `show_callout`). In the air the car follows the road's centre line, so a
  jump never lands in a wall (the first try flew straight and hit the bend after Level 1's
  ramp); walls still count. Slower than 200 px/s it only hops, under 90 nothing happens.
  `track_test` checks each pad and ramp sits on the road, 80+ px from any gate, with 450 px of
  gentle road after it. Not obstacles: nothing on the road blocks the car.
- **Night circuit look, a new car, effects and sounds.** *Why:* the same request ("pick an
  artstyle either minimalist or very stylish... effects like sparks or crash or even sound").
  The style chosen is very stylish: the race is a night circuit in the Cobalt & Sun colours.
  - **Track** (`track_builder.gd`): dark asphalt (new `Palette.ROAD`, `ROAD_EDGE`,
    `ROAD_CROWN`, `LAMP`) instead of the green road. The white limit lines glow, gold lane
    dashes, street lamps every 300 px throw warm pools of light, tyre stacks sit outside the
    tight bends, a grandstand with a crowd and a FOURWD banner sits beside the start, and a lit
    gantry spans the road there (drawn over the cars). The field gets a scatter of far-off
    lights. The menus' maps keep the green `TRACK`.
  - **Car** (`scripts/car_look.gd`, replacing the Polygon2D shapes in `Car.tscn`): an
    open-wheel racer, red-orange with INK outlines, gold stripes and a gold-helmeted driver.
    The four wheels stand clear of the body so both steered axles show. Headlight beams, a red
    underglow, tail lights that flare on the brakes and an exhaust flame on boost. Same
    38 x 60 footprint as the collision box.
  - **Effects** (`scripts/car_fx.gd`): sparks while scraping a wall, a burst of sparks and
    flying bits plus a harder shake on a counted hit, tyre smoke on a slide, red light trails
    and speed lines when fast, a dust ring on landing.
  - **Sounds** (`tools/generate_sfx.py`, still no outside assets): boost whoosh, crash, wall
    scrape (looped while grinding), take-off, landing thump and a trick chime.
- **Cars 20% slower, roads 30% wider.** *Why:* the user: "since its getting very difficult on
  mobile i want to reduce car speed and increase track width". `LEVELS` `max_speed` and
  `accel_force`, and `car.gd` `boost_accel`, x0.8; `drag` / 0.8. The cruising speed drops a
  fifth (Level 1: 334 -> 268 px/s) and builds just as gradually as before. Roads x1.3: 88 / 75
  / 72 / 68 / 64 / 62 / 60 -> 114 / 98 / 94 / 88 / 83 / 81 / 78 px (still narrowing from Level 3
  on); `track_test` passes on every level unchanged. The tracks changed, so the levels have new
  ids 17-23 (`reddit/src/server/daily.ts` `LEVEL_IDS` too) and the Reddit day and overall boards
  have a new key tag (`wide:`), so no old time mixes in. Local saves for ids 10-16 stay in
  `save.json` unused; Level 1 is the only one open again. Medals re-set from a bot lap of each
  level (27.6 to 41.7 s); the bot hit 1 wall in all seven levels (23 before the change).
- **`npm run export:godot` no longer waits forever.** *Why:* Godot 4.7 here now finishes the Web
  export (and `--import`) and then never exits; it does the same on the last commit, so it is
  the machine or the engine, not this change. `reddit/tools/export-godot.mjs` watches each Godot
  run: once every file it should write is there, Godot gets 20 s (5 s for the track shapes) and
  then that process tree alone is stopped (`taskkill /T`) and the script carries on.

## 2026-11-21

## 2026-11-21

- **Five wall hits and out (was three).** *Why:* the user: "game is still very difficult, but i
  guess we can make the hit limit to 5". `game.gd` `MAX_WALL_TOUCHES` 3 -> 5: hits 1-4 warn (the
  fourth says LAST WARNING), the fifth is GAME OVER. How to Play's pips and "5 WALL HITS = OUT"
  and the level screen's "1 LAP · 5 WALL HITS AND YOU'RE OUT" now read the number from
  `game.gd`, so the next change is one line. The HUD's pips size themselves to fit their box
  (five fit in both layouts). `rules_test` drives the real car through all five hits (and six in
  a casual race, still no limit); `capture_screens` rams five times for the game-over shot.

- **The Android app turns with the phone** (`project.godot`
  `display/window/handheld/orientation=6`, sensor). *Why:* the user asked whether landscape would
  be easier on a phone and chose to allow both. The setting held the string `"portrait"`, which
  Godot 4 reads as the number 0 = landscape, so an APK was most likely locked sideways. Every
  screen already has both layouts and `Layout` refits when the window turns. A landscape touch
  race (pads in the bottom corners, no legend) and How to Play were captured and look right.
  The Reddit post is unchanged: it follows the browser window, upright or sideways.

- **Gradual acceleration, stronger brakes.** *Why:* the user, playing on a phone: "make the
  accellartion slower and more gradual, it instatly hits full speed", "make the breaks stronger".
  - The drive (`LEVELS` `accel_force`), `rolling_resistance`, `drag` and `boost_accel` are all
    0.4x what they were (`car.gd`, `game_data.gd`). The cruising speed is where drive meets
    resistance, so it is unchanged on every level, but the car takes ~2.5x as long to get there:
    half speed in 1.1 s (was 0.45 s), 90% in 3.2 s (was 1.3 s). Boost peaks at the same speed.
  - Lifting off slows the car less now (1 s of coasting keeps 59% of its speed, was 30%), and
    `brake_force` is doubled (600 -> 1200): a stop from cruising speed takes 0.3 s (was 0.45 s)
    and a third less road. Reversing builds up gradually too.
  - The driver bot's laps of all seven levels got ~5% slower and hit walls less (29 -> 23 when
    pushing, 17 -> 12 when careful), so every medal target moved up 5% to stay as hard.
  - `touch_test`'s "one pad up drives the car forward" now expects 40 px/s after 0.4 s (it
    reaches ~66). All four Godot suites pass. **Not checked:** how it feels on a real phone.

- **Phone fixes from a test in the Reddit app.** *Why:* the user played on a phone and asked:
  "How to play instructions dont translate to joystick/pad UI", "Reduce the sensitivity on
  mobile joystick", "Remove the instruction while playing on mobile".
  - **Gentler steering on the thumb pads** (`touch_controls.gd`): full lock now needs a 60 px
    slide (`STEER_TRAVEL`, was 52) and the response is curved (`STEER_CURVE` 1.7), so a small
    slide turns the wheels only a little: a 30 px slide gives 25% lock (was 53%); a full slide
    is still full lock. Up / down (drive, boost, drift, brake) are unchanged, and so are the
    gestures. The knob is drawn where the thumb is on each axis.
  - **No legend during a touch race** (`hud.gd`): the DRIVE / BOOST / DRIFT / BRAKE card covered
    the road ahead. The keyboard legend stays (H hides it); `fade_hint()` is gone.
  - **Pad icons look like the pads** (`HudStyle.pad_icon()`, How to Play and the Reddit loading
    screen): a deep-blue well with the pad's red (FRONT, left) or gold (REAR, right) ring and its
    knob, pushed the way to slide with a white chevron behind it (or centred between two for
    "slide either way"). The old icons were plain rings with arrows, and DRIVE / DRIFT used a
    grey ring that matched neither pad. The touch legend now reads red pad "/" gold pad for
    either one (DRIVE, DRIFT) and "+" for both at once (BOOST, BRAKE). `HudStyle.cap()` is now
    for key caps only. The loader (`game.ts` `padIcon`, `game.css`) draws the same pads as SVG.
  - Checked: all four Godot suites (`touch_test` checks the new steering curve), 36 server
    tests, typecheck; the loader legend viewed at phone size with no console errors; web build
    re-exported; screenshots recaptured (`mobile-how-to-play.png`, `mobile-race.png` with no
    legend). **Not checked:** how the steering feels on a real phone.

- **Smaller tyres and hitbox, less drift.** *Why:* the user found the game very hard: "make the
  tyres a bit small by few pixels so that the hitbox is also smaller", then "reduce drift".
  - `Car.tscn`: each tyre is 6 x 14 px (was 8 x 18), 1 px further in (x = 16) and the rear pair
    1 px forward, so they still stick out past the body. The collision box shrinks to match the
    drawing, 38 x 60 (was 42 x 63); a tyre on the white line is still a hit.
  - `car.gd`: `grip_accel` 800 -> 1400 and `traction` 6 -> 30, so a slide is pulled back to where
    the wheels point about five times faster. Full lock at top speed slides 16% sideways on
    average (was 25%). The handbrake keeps its 20% share of the pull and still drifts (55%,
    was 62%).
  - Measured with a scratch bot lapping all seven levels once (pure pursuit, same driving each
    time). Wall hits, driving hard: 52 before, 41 with the smaller box, 29 with both changes.
    Driving carefully: 29 before, 22 with the smaller box. Laps came out 0.6-3 s faster, so the
    medal targets are a little easier to reach.
  - Checked: all four Godot suites pass; web build re-exported; screenshots recaptured.

- **Renamed the game to fourwd.** *Why:* the user asked to change the name everywhere; it matches
  the Reddit app (`fourwd`).
  - On screen: the main menu title (FOURWD), the window and app name (`project.godot`
    `config/name`), the Android label, the Reddit post page and loader (`splash.html`,
    `game.html`; their CSS shows it in capitals), the daily post title ("fourwd: Daily Circuit
    #n", new posts only; Reddit cannot retitle old ones) and the moderator menu item.
  - Ids and files: the Android app id is `com.saini.fourwd` (it installs beside old test
    builds as a new app), exports are named `fourwd.*`, and the theme is `ui/fourwd_theme.tres`.
  - Docs: both READMEs, CLAUDE.md, the Devpost draft and the design brief.
  - Kept on purpose: the project folder `FourWheelSteer`, the GitHub repo `4WD`, the reference
    kit folder `Four Wheel Steer — Design System/`, older changelog entries, and comments that
    describe the four-wheel-steering mechanic.
  - Saves kept: on desktop Godot names the `user://` folder after the project, so
    `game_data.gd` now reads `save.json` from the old "Four Wheel Steer" folder (`OLD_NAMES`)
    until the next save writes it under "fourwd". Checked: the old save loads (How to Play seen,
    seven records). The web build's `user://` is `/userfs` whatever the name, so Reddit players
    keep theirs; Android's went with the old app id. The Reddit boards live on the server.
  - Checked: all four Godot suites, 36 server tests, typecheck; web build re-exported;
    screenshots recaptured (the menu reads FOURWD).

## 2026-11-20

- **Ranked = one lap, a new Casual mode, seven maps half as long again, one map per weekday.**
  *Why:* the user found 3-lap races with three strikes too hard, and set the daily-maps direction:
  ranked races (leaderboards and the Daily Circuit) are one lap; a separate casual mode plays
  every map for three laps with no wall-hit limit, timed only; every map grows by about 50% with
  new corners matched to its difficulty; and two new maps make seven, one for each weekday,
  Monday the easiest.
  - **Modes** (`Game.casual`, `RANKED_LAPS` 1, `CASUAL_LAPS` 3; `active_race()` sets the laps).
    Ranked is the old flow with one lap: medals, unlocks, the leaderboard, three strikes. Casual
    (`Game.goto_casual()`, the main menu's **Casual** button, and a **CASUAL** button on Today's
    Circuit): every map open, three laps, wall hits ignored, no medal, nothing sent online; the
    best 3-lap time and lap per map are kept apart in `save.json` (`casual_best`, `casual_lap`)
    and the results card says NEW BEST when one falls. Casual offers Next, on Reddit too.
  - **Maps** (`game_data.gd` `TRACK_1`..`TRACK_7`, `tools/preview_track.py`): Levels 1-5 keep
    their character, scaled up and given new sections (Mon: a broad infield sweep and a long S;
    Tue: a hairpin tongue; Wed: an S-loop through the infield; Thu: a hairpin tongue up from the
    bottom; Fri: a second hairpin tongue). Laps are 7.4-10.8k px, about 1.5x. Two new maps:
    Level 6 (Saturday, road 62, top speed 745: chicane, kinked hairpin rows, a two-row
    switchback) and Level 7 (Sunday, road 60, top speed 765: deep esses, kinked rows, two
    tongues, a switchback). From Level 3 on each is still narrower and faster than the last.
  - **New permanent ids 10-16**: the shapes changed, so old records (ids 1, 2, 3, 8, 9) stay
    retired rather than landing on different tracks. Old saves keep them, unused.
  - **Medal targets** are now for one lap, from a simple bot's laps (gold ~ +10%, silver ~ +40%,
    bronze ~ +80%); the bot finishes all seven. Still rough until real laps.
  - **Reddit server** (`daily.ts`): `LEVEL_IDS` = 10..16 and `levelOfDay` follows the UTC weekday
    (Daily Circuit #1, 16 Nov 2026, was a Monday). The day and overall boards moved to
    `1lap:board:<day>` and `1lap:overall` so old 3-lap times never mix with 1-lap ones; level
    boards are new by id. Streaks carry on. The post text says seven circuits.
  - **Screens:** Today's Circuit says "THURSDAY CIRCUIT" and "1 LAP"; the level grid is four
    columns (two on a phone) with the weekday on each card and a line saying the mode's rules;
    the main menu's card starts below the subtitle so the extra button fits. The splash says
    e.g. "Thursday · 1 lap · top speed 700" (`tracks.ts` now carries `weekday`).
  - Tests: `rules_test.gd` checks seven levels, weekdays, new ids, difficulty order, medal order,
    both modes and that casual ignores wall hits; `leaderboard_test.gd` the CASUAL button and the
    casual grid on Reddit; `daily.test.ts` the weekday rotation. Screenshots regenerated (plus
    `*-casual.png` and `mobile-level7-tongue.png`).

- **Reddit avatars on the leaderboard.** *Why:* the user picked it from the to-do list; it makes
  the boards feel like Reddit.
  - Server (`reddit/src/server/avatars.ts`): `GET /api/leaderboard` rows carry `avatar`, the
    player's snoovatar URL (`reddit.getSnoovatarUrl`), and `GET /api/init` carries the viewer's
    own. Each name is looked up once a day (redis `avatar:<name>`, 24 h expiry, "has none"
    cached too; a failed lookup is retried next time). Only Reddit-hosted https images are passed
    on, since a web view may only show media hosted on Reddit.
  - Page (`reddit/src/client/avatar-image.ts`, `FWS.avatar(url, done)`): loads the picture,
    keeps the top square (a snoovatar is a tall full-body image, so that is the head) and hands
    Godot a 96 px PNG in base64. Only Reddit's image hosts and the page's own host are loaded.
  - Game: `AvatarBadge` (`scripts/avatar_badge.gd`) draws the round avatar with an INK ring on
    every leaderboard row and beside "Racing as". A player without a snoovatar, or a picture the
    web view refuses, shows their initial on a colour picked from their name (Appwrite boards
    are initials only). `Reddit.avatar()` loads each URL once.
  - **Not yet seen on Reddit:** the docs do not say whether the web view may fetch from
    `i.redd.it`. If it may not, every row shows initials and nothing breaks; the next step would
    be the server fetching the picture itself (needs `permissions.http.domains` and Reddit's
    review). The local server (`npm run local`) gives two pretend players a drawn avatar served
    from its own host, so the whole path runs under the strict local policy.
  - Tests: `avatars.test.ts`, `avatar-image.test.ts`, and the leaderboard test checks the badges.

- **A tyre on the white line is a wall hit; a clearer race HUD; key caps on the loading screen.**
  *Why:* playtesting on Reddit, the user saw the tyres ride over the track edge without a hit,
  found the top of the desktop HUD crowded, and wanted the loading screen's controls to match the
  rest of the game. Road and car sizes are unchanged.
  - `Car.tscn`: the collision box grew from 30 x 58 to 42 x 63 so it covers the drawn tyres
    (they reach 21 px either side). The car now stops, and the hit counts, the moment a tyre
    reaches the wall; before, the tyres could cross the line and 3-4 px of kerb first. Fully
    steered front wheels can still poke ~4 px past the box. A lap bot still finishes every
    level, with about 2 more hits a lap than before (tyre touches now count).
  - `track_builder.gd`: the white limit line (`LIMIT_WIDTH` 5 px) now sits wholly outside the
    road, so the green-to-white edge is exactly the wall; the kerb and casing move out by the
    same 5 px (still inside `BEND_MARGIN`). The track test checks the new outer edge.
  - Race HUD, wide keyboard window: the mini map moves to the bottom-left corner and the
    controls legend to the bottom-right (two pairs a row), so the top row is only lap, timer
    and best. **H** hides the legend, leaving an "H CONTROLS" chip, and the choice is saved
    (`Game.is_controls_hidden()`, `settings.controls_hidden` in `save.json`). Touch layouts keep
    the old places: the bottom corners belong to the thumb pads.
  - Reddit loading screen (`game.html`, `game.ts`, `game.css`): the one-line sentence is now the
    game's own legend on a cream card: key caps (W S DRIVE, A D FRONT, arrows REAR, SHIFT
    BOOST, SPACE DRIFT, ESC PAUSE) or, on a phone, thumb-pad icons (FRONT, REAR, DRIVE, BOOST,
    DRIFT, BRAKE).

- **The sample layouts too: Today's Circuit, the results card, the pad names.** *Why:* the user
  wants the layout ideas from the Cobalt & Sun samples as well ("I did not mean no other UI
  changes").
  - Today's Circuit (`level_select.gd` `_build_daily`): a tilted DAY tag above a left-aligned
    title (beside it on a desktop); the card holds the track, CIRCUIT + the level's name with a
    3 LAPS tag, TOP SPEED and YOUR BEST tiles sunk into the card (with the medal chip), and the
    three medal targets as equal chips; then a full-width DRIVE with an arrow, Back (cream)
    beside How to Play (red-orange), and a chequered strip along the bottom of the screen. On a
    desktop the track sits beside the details and the buttons go under the details.
  - Results card (`hud.gd`): a medal disc on two ribbons poking out of the card's top edge (a
    red disc with a cross after a game over), an ink title, the times as rows in a sunk well
    (TOTAL big, BEST, BEST LAP; game over: TIME, LAP, WALL HITS), on Reddit the place on a gold
    plate ("#12 / TODAY'S RANK / of 340 racers"), the chips (streak now red-orange), the
    countdown with a clock, and streak flair as a switch row. Retry sits beside Next /
    Leaderboard, Menu under them, with line icons.
  - Thumb pads: FRONT / REAR on cream chips above the pads.
  - `HudStyle`: `tag()` (tilted chip; it sits in a plain holder because containers reset
    rotation), `icon()` (line icons from SVG path data via `Image.load_svg_from_string`, cached),
    `add_chequer()`.
  - Tests: `leaderboard_test.gd` reads the rank from the plate now. All suites pass; screenshots
    regenerated.

- **New look: "Cobalt & Sun", applied everywhere.** *Why:* the user wanted a more saturated,
  less generic UI with more depth and shadow; of three sample themes they picked Cobalt & Sun
  and asked for it across the whole app with no other changes. Layouts, text and behaviour are
  unchanged; only colours and depth styling moved.
  - `ui/Palette.gd`: cobalt `BG` backdrop with darker `BG_STRIPE` stripes, cream `SURFACE` cards,
    sun-gold `GOLD`, red-orange `POP` (replaces the player blue: `BLUE*` tokens are now
    `POP*`), a deep navy `INK` for outlines and lips, `FIELD` for the race ground, `BG_RAISED`
    for deep-blue map/pad wells, `KERB`. `TEXT` is now dark ink (most text sits on cream);
    `TEXT_LIGHT` / `TEXT_LIGHT_MUTED` are for text straight on the backdrop or the track.
  - Theme: every button and card has a 3 px INK outline and a hard INK lip drawn below its rect
    (`expand_margin_bottom`), over a soft navy shadow; pressed buttons lose the lip and their
    label drops. Gold primary, red-orange `ButtonSecondary`, cream `ButtonGhost`, red danger,
    cream `LineEdit`, and an inked slider.
  - `ui/hud_style.gd`: `glass()` is replaced by `panel()` (raised cream) and `inset()` (a sunk
    well); new `chip()`, `text_on()`, `style_sticker()` (coloured words with an INK outline,
    for medal titles and gold headings on cream); `style_title()` is now white on a hard INK
    shadow; `add_backdrop()` draws the striped cobalt; `controls_legend()` takes the action
    words' colour.
  - Race: deep-cobalt field, red-and-white kerbs and an INK casing outside each wall with the
    road's shadow dropped onto the field (replacing the green glow), a red car with a gold
    stripe and nose, red (front) and gold (rear) thumb pads with INK rims, a cream speedometer,
    and a mini map on a deep-blue screen. The track test now checks the kerb's outer edge.
  - Menus: Today's Circuit draws its track on a deep-blue screen; level cards are cream with a
    medal-coloured bar; results/pause/settings titles are stickers. The main menu's gold halo
    is gone (the flat backdrop replaces it).
  - Reddit: the post splash and the loading screen use the same colours (rings and lips are
    box-shadows there, so the 512 px post still fits). Screenshots regenerated.

- **Faster loading on Reddit: the engine downloads gzipped and is cached.** *Why:* the user picked
  loading time from the to-do list; the ~38 MB `index.wasm` was nearly the whole wait.
  - `reddit/tools/export-godot.mjs` also writes `public/index.wasm.gz` (gzip -9: 37.7 MB -> 9.7 MB)
    and `ENGINE_VERSION` (a hash of the wasm + pck) into `public/godot-config.js`. Devvit uploads
    web-view files as they are, so this does not depend on Reddit's CDN compressing anything.
  - New `reddit/src/client/engine-files.ts`: wraps `window.fetch` for exactly `index.wasm` and
    `index.pck` (the names Godot's loader asks for). `index.wasm` is served from `index.wasm.gz`
    through `DecompressionStream('gzip')` as it arrives, so streaming compile and the loading bar
    still work. Both files are kept in the Cache API (`fws-engine-<version>`), so a returning
    player downloads nothing; older versions' caches are deleted.
  - Falls back to the plain `index.wasm` if `DecompressionStream` is missing or the `.gz` fails; a
    body that is not gzip (a server already unzipped it) passes through; storage blocked in the
    web view just means no cache; a damaged cached copy is deleted so the next start re-downloads.
  - Tests: `src/client/engine-files.test.ts` (8, fake network and Cache API), run by `npm test`
    and typechecked by the new `tsconfig.client-test.json`. Checked in `npm run local`: first load
    fetched `index.wasm.gz` (never `index.wasm`) and booted; a reload fetched only `index.js`.
    Not yet measured on a phone in the Reddit app.

- **Opt-in streak flair.** *Why:* the user picked it from the Reddit-y to-do items.
  - On the Reddit results card a logged-in player gets **SHOW MY STREAK AS FLAIR**. Turning it on
    sets their user flair in the app's subreddit to "🔥 4-day streak" (gold, dark text);
    pressing again turns it off. It is off until the player chooses it.
  - Turning it on saves the flair the player had (text and CSS class); turning it off puts that
    back, or removes ours if they had none. Template colours of their old flair are not kept
    (Reddit's API does not report them).
  - It follows the streak: after each race, and once a day in the 00:00 UTC job for everyone who
    has it on, so a lapsed streak changes to "🏁 Daily Circuit racer" instead of showing an old
    number.
  - Server: new `src/server/flair.ts` (no Devvit imports; `FlairSink` is Reddit in `index.ts`,
    a fake in tests and in `tools/serve-local.ts`), `POST /api/flair {on}`, and `flairOn` in the
    init and run responses. If Reddit refuses (no flair permission, flair disabled), nothing is
    stored and the button says FLAIR UNAVAILABLE. The `Store` interface gained `hDel`/`zRem`.
  - Game: `Leaderboard.set_flair()` / `flair_changed`, `Reddit.flair_on`, the toggle in
    `hud.gd`.
  - Tests: `src/server/flair.test.ts` (7: off by default, saves and restores the old flair,
    follows a race, refused change stores nothing, the daily refresh ends a lapsed streak);
    `leaderboard_test.gd` +4 (offered and off, on, off, refused). Checked end to end against
    `npm run local`. Not verified on real Reddit: whether the app account may set flair there
    (the subreddit may need user flair enabled).

- **Credit on the post.** The splash shows "by u/donomadoit" under the title (the user's
  Reddit name, given for the credit line). Still fits a 512 px post.

- **One tap from the post, today's track on the post, a player README, a Devpost draft.**
  *Why:* the user asked to work through the rest of the to-do list.
  - **Reddit opens on Today's Circuit** (`scripts/main_menu.gd`): inside a Reddit post the game
    skips the menu once, on the way in, and lands on Today's Circuit (or the Leaderboard when the
    post's Leaderboard button was used; `Reddit.start_handled`). How to Play is no longer forced
    on first launch there: Today's Circuit has a "? HOW TO PLAY" button, and How to Play's GOT IT
    returns to Today's Circuit. Back still reaches the menu. Off Reddit nothing changes.
  - **The post shows today's track** (`reddit/public/splash.html`, `src/client/splash.ts`): a
    card with a picture of the circuit (green road, white edges, gold start line), its name, laps
    and top speed. The shapes come from the game itself: `reddit/tools/track-shapes.gd` writes
    `src/client/tracks.ts`, and `npm run export:godot` now runs it. The generic tagline hides once
    the card shows, and the steering-demo car shrinks to fit, so the screen fits a 512 px tall
    post (checked at 390x512 in a browser under the local strict CSP: no overflow, no errors).
  - **`reddit/README.md`** now starts with a player section (how to play, controls, the trick,
    daily rules, boards, streaks, data) for Devpost and app review; the developer notes below it
    are brought up to date (the bridge is in use, the API routes, `tracks.ts`).
  - **`docs/DEVPOST.md`**: a draft of the Devpost text (pitch, what it does, how to play, how it
    was built, what changed since 11 Nov), with the links and checks still to fill in.
  - Looked into Devvit Journeys: the protocol exists, but no SDK release (checked 0.15.3 and the
    newest 0.15.4) exposes it to apps, and it refuses events from playtest versions and from
    apps Reddit has not allowlisted. Left on the to-do list as blocked.
  - Tests: `leaderboard_test.gd` +3 (Reddit opens on Today's Circuit, Back shows the menu with
    no bounce, the post's Leaderboard button opens the boards). All suites pass.

- **Reddit results card: today's place, streak, countdown, and a TODAY board.** *Why:* the
  user picked the to-do item "result card on Reddit" next (Delightful UX / Daily Content).
  - After a finish inside a Reddit post the results card shows an inset strip under the times:
    "POSTING YOUR TIME..." until the server answers, then the place on the day's board ("#12 OF
    340 TODAY", or "ON DAY n" on an older post), a green NEW BEST chip and a gold "4-DAY STREAK"
    chip, and a live "NEXT CIRCUIT IN h:mm:ss" countdown. Logged out it says LOG IN TO RANK; with
    no answer, COULDN'T REACH REDDIT. The gold button is **Leaderboard** (the next step), which
    opens the Leaderboard screen on the new TODAY board. Off Reddit nothing changes.
  - Server: `GET /api/init` and `POST /api/run` now also return `nextCircuitInMs` (time to the
    next 00:00 UTC, `msUntilNextDay` in `daily.ts`). It is a duration, so a wrong device clock
    cannot skew the countdown. +1 server test (13).
  - Game: `Leaderboard.run_recorded(info)` hands the server's answer to the card;
    `Leaderboard.DAY` fetches the day board; `Leaderboard.open_on_day` starts the screen there.
    The Leaderboard screen on Reddit is OVERALL (still first), TODAY, then one board per level.
    `Reddit.is_today` comes from `/api/init`. `game.gd` shows the card, then connects to
    `run_recorded`, then posts the time.
  - Tests: `leaderboard_test.gd` +9: the TODAY board, and a real finish on Reddit through the
    stand-in server (place, chips, countdown, the Leaderboard button opening TODAY, logged-out and
    no-answer wording). It puts the save file back afterwards. `capture_screens.gd` shoots the
    card (`*-reddit-results.png`). Not verified on real Reddit yet.

- **Less drift, one circuit a day on Reddit, a picture-only How to Play, pads in mobile view.**
  *Why:* the user's first playtest on Reddit: the car drifted into the walls, the level screen
  offered Level 1 and Level 4 instead of just today's map, How to Play had too many words, and
  the thumb pads never appeared in the browser's mobile view.
  - **Handling** (`scripts/car.gd`): tyre grip 520 -> 800, rear cornering stiffness 3100 -> 4200
    (now stiffer than the front, so the tail stays planted), and a new `traction` pull (6/s) that
    eases the sideways speed toward what the wheel angles ask for, so the car goes where its
    wheels point. Crab-walk and the pivot still work (the pull aims at their own no-slip motion),
    and the handbrake keeps 20% of the pull (`handbrake_traction`), so its drift stays. Measured
    with a scratch probe at top speed: steering front and rear opposite ways slid 42% sideways
    on average before, 28% after. A driver bot lapping all five levels the same careful way
    touched the walls 26 times before and 9 after, and lapped 0.7-5 s faster on every level.
  - **Reddit: Today's Circuit.** Inside a Reddit post, Play now opens one screen with only the
    day's level: a diagram of the circuit (new `TrackDiagram` control, `scripts/track_diagram.gd`),
    "DAY n", its name, top speed, your best, the three medal times as chips, and DRIVE. The grid of
    five levels is shown only outside Reddit. `Game.has_next_level()` is false on Reddit, so the
    results card offers no "Next"; `Game.daily_index()` finds today's slot. The screen rebuilds
    when the day's data arrives (`Reddit.init_loaded`).
  - **How to Play** (`scripts/instructions.gd`): the three sentences are gone. Four glass tiles
    (FRONT, REAR, SPIN TURN, SIDEWAYS), each a car with the steered wheels lit, its key caps (or
    blue/gold thumb pads on touch) and a one- or two-word name; then three red pips with
    "3 WALL HITS = OUT"; then the other controls as caps. `HudStyle.cap()` (was `_cap`) draws one
    cap and knows a new "<>" token (a pad slid either way); `controls_legend()` takes an `omit`
    list.
  - **Thumb pads in mobile view** (`scripts/layout.gd`, `scripts/touch_controls.gd`): the pads
    used to appear only after a real touch, and a desktop browser's mobile view sends mouse
    clicks, so they never came up. Now touch mode also starts on in a browser that reports a
    touchscreen, and turns on when a phone-shaped window is clicked with a real mouse; the mouse
    then drags a pad like a thumb (one pad at a time). Mouse events Godot copies from a touch are
    ignored, so a touch never counts twice.
  - **Tests:** `touch_test.gd` +6 (mouse in a portrait window, a wide window stays keyboard, no
    double-counted touch), `leaderboard_test.gd` now checks the Reddit screen (one diagram of
    today's level, only DRIVE and Back, no next level) and the five-card grid off Reddit.
    `capture_screens.gd` also shoots Today's Circuit. All pass. Not verified: how the new grip
    feels to a person, or the pads on a real phone inside Reddit.
  - Also: the app is registered as **`fourwd`** (`reddit/devvit.json`, `package.json`; `devvit
    init` added `"license"` and the `dev.subreddit` playtest setting).

## 2026-11-17

- **Mute button, shaded menus, a Reddit leaderboard, harder Levels 3-5.** *Why:* the user's
  requests: a mute button everywhere, more depth in the menus and options, a leaderboard on
  Reddit with the lowest time across all maps on top, and difficulty that rises across the maps.
  - **Mute** (`scripts/mute_button.gd`, new `MuteButton` autoload): a speaker button in the
    top-right corner of every screen, drawn above everything (pause and results cards too). It
    mutes the master bus, is saved as `settings.muted`, and leaves the volume slider alone. The
    race HUD moved its pause button and best-times card left to make room.
  - **Menus:** solid buttons are raised (a darker front edge, a shadow; they sink when pressed),
    ghost buttons get a glass fill, cards and dialogs cast deeper shadows. The main menu's buttons
    sit on a glass card under a lit title; Settings has a heading; level select uses raised cards
    with a medal-coloured top strip, a medal chip, and "finish Level N first" on locked ones.
    Titles share `HudStyle.style_title`.
  - **Reddit leaderboard.** The Devvit server (`reddit/src/server/daily.ts`) now keeps three
    kinds of board in redis: per level (`level:<id>`, best time ever), OVERALL (`overall`, the sum
    of a player's bests on all 5 levels, only once they have all 5, lowest first), and the day
    board. Each day one level is featured, in turn (`levelOfDay`); only a run on it moves the day
    board and the streak. `POST /api/run` takes `{levelId, timeMs}`; `GET /api/leaderboard` takes
    `board=overall|level|day`, `level` and `limit`. The level ids must match `game_data.gd`
    (`LEVEL_IDS`).
  - **Game side:** new `Reddit` autoload (`scripts/reddit.gd`) reads `window.FWS` through
    `JavaScriptBridge.get_interface` (never `eval`). `Leaderboard` now talks to Reddit when it is
    there and Appwrite otherwise. The Leaderboard screen opens on OVERALL, shows "Racing as
    u/name", your rank and how many maps you have, medal badges for the top three and your own
    row in blue. Level select marks the featured level TODAY, and it is playable even if locked.
    The post's splash has a **Leaderboard** button that opens the game on that screen.
  - **Harder Levels 3-5** (1 and 2 unchanged): Level 3 road 76 -> 72 px, top speed 650 -> 665,
    deeper esses. Level 4 road 74 -> 68, speed 680 -> 700, its switchback hairpins pulled 20 px
    tighter. Level 5 road 72 -> 64, speed 700 -> 725, its inlet 40 px narrower.
  - **Wiggles on Levels 4 and 5** (the user: "there's just hairpins"). Level 4 gained esses along
    the top straight and a chicane along the bottom; Level 5 esses before the inlet, along the
    bottom and up the left side. Each ess is spaced wide enough to survive the bend-rounding pass
    (a first, tighter try came out as small bumps). Laps grew 3-4 % (L4 6950 px, L5 7220 px), so
    their medal targets went up to match (L4 80/103/133 s, L5 85/110/143 s); still estimates.
  - Dropped an attempted Wi-Fi phone test (`npm run phone`): Godot's web audio needs https, so a
    phone on plain http could not start the game. The user chose to skip it.
  - **Tests:** new `tests/leaderboard_test.gd` (the Reddit path against a stand-in server, the
    screen, the featured-level unlock, mute). `reddit` server tests: 12 (overall board, level
    boards, featured-level-only streaks). All game tests pass. `tests/capture_screens.gd` now also
    shoots the main menu, settings and leaderboard. Not verified: the board on real Reddit, a
    phone, or how the new widths and speeds feel to drive.

- **Five levels, three strikes, key-cap controls.** *Why:* the user's own redesign of the level
  set and rules, plus a request for bolder, friendlier instruction text.
  - **Levels: 8 -> 5.** Old Level 1 is gone; old 3 is now Level 1, old 2 stays Level 2, old 4 is
    Level 3. Old Level 5 and the three obstacle levels (6-8) are removed, so no map has cones,
    walls or ramps any more. Each moved level kept its own speed and medal targets.
  - **Two new, harder circuits.** Level 4 (74 px road, 6810 px lap, top speed 680): a two-hairpin
    switchback and esses. Level 5 (72 px road, 6950 px lap, top speed 700): three hairpins, in a
    deep inlet and a double switchback. Their medal targets are estimates, not driven times.
  - **Three wall hits = game over** (`game.gd` `MAX_WALL_TOUCHES`). `car.gd` emits `wall_touched`
    once per new contact: a scrape, a rest against the wall, or a pinball across the road inside
    one second counts once (`WALL_RELEASE_TIME`, `WALL_REARM_DISTANCE`, `WALL_TOUCH_GRACE`). The
    count runs over the whole 3-lap race. Hits 1 and 2 flash the screen edge red with a banner;
    hit 3 stops the car and shows a GAME OVER card (Retry / Menu). A game over saves nothing: no
    best time, no medal, no leaderboard entry, and the next level stays locked. Not applied in the
    hidden multiplayer. The HUD gained a WALL HITS readout (three pips).
  - **Controls legend.** The race hint was one thin line of body text; it is now a strip of key
    caps with bold labels (W S DRIVE, A D FRONT, arrows REAR, SHIFT BOOST, SPACE DRIFT, ESC
    PAUSE), or thumb-pad icons on touch (one pad up DRIVE, both up BOOST, one down DRIFT, both
    down BRAKE). Built by `HudStyle.controls_legend()`; it wraps to two rows on a phone. How to
    Play shows the same legend and a new line for the three-hits rule.
  - **Bolder body text.** Only Barlow Regular is bundled, so the theme's `LabelBody` now uses an
    emboldened `FontVariation` of it (How to Play, menu subtitle, leaderboard notes).
  - **Saves survive the reorder.** Levels now carry a permanent `id`; `save.json` records and the
    leaderboard are keyed by it (ids match the old slot numbers, so existing files need no
    migration and each kept track shows its own old times). The stored `unlocked` counter is gone:
    a level is unlocked when the one before it has a best time.
  - **Left in place, unused:** the obstacle code (`cone.gd`, `ramp.gd`, `_build_obstacles`,
    `car.hit_cone` / `jump`) and the hidden multiplayer's own wide track.
  - **Tests:** new `tests/rules_test.gd` (23 checks: level table, what counts as one hit, the
    warnings, game over, save file untouched). `track_test.gd` also checks that the road never
    runs into another part of itself (it bounds how close a hairpin's legs may be).
    `touch_test.gd` still passes 31/31. `tools/preview_track.py` has the five presets.
  - **Screenshot tooling:** `tests/capture_screens.gd` regenerates `docs/screenshots/`, launched
    through `tests/run_offscreen.ps1`, which runs Godot on its own invisible Windows desktop.
    A normal capture window, even a hidden one, takes keyboard focus and swallows typing.
  - Verified on Godot 4.7: the three tests, and screenshots at phone (860x1520) and desktop
    (1280x720) size of the countdown, race, wall warning, game over, both new tracks, How to Play
    and level select. The Reddit wrapper was re-exported. **Not verified:** how hard three hits
    over three laps is to actually drive, the new levels' medal times, a real phone, Reddit.

## 2026-11-16

- **Smooth track edges, a shaded HUD and a mini map.** *Why:* the user spotted the road's inside
  edge looping back over itself beside the Level 1 start line, found the HUD flat and low-res, and
  asked for a mini map.
  - **The loop was in the centre line, not just the edge.** The uniform Catmull-Rom spline kinks
    where two waypoints sit close together (Level 1's last two are 141 px apart between 440 px and
    800 px neighbours), giving a centre-line radius of 11 px on a road 50 px to each side, so the
    offset edge folded. 6 of the 8 tracks and the multiplayer track folded somewhere.
    `track_builder.gd` `centerline()` now: centripetal Catmull-Rom -> points resampled 10 px apart
    -> any bend tighter than half the road width + 24 px is relaxed until it clears.
  - **What that changes for players:** tight corners moved by up to about 33 px and are rounder,
    so tracks 2-5 are up to about 3 % shorter and their hairpins a little easier. Saved best times were set
    on the old shapes and were left alone. The start slot is now a fixed 60 px behind the line
    (it was 5 samples, which meant 39-80 px depending on the track). Gates and obstacles keep
    their `t` but are snapped to the nearest centre-line point.
  - **Also fixed:** the road fill left a sliver of background showing across the track just
    before the start line (the band polygon never closed the loop). The road is now a closed
    ribbon mesh.
  - **Track look:** the surface is one `MeshInstance2D` of ribbons shaded by vertex colour (a soft
    green glow outside the walls, darker road beside them, a lighter crown; `Palette.TRACK_EDGE`
    is finally used), on a faint grid that gives a speed reference off the road. Gate 0 is a
    chequered strip; the next gate is gold with a glow; gate numbers are flat paint. Barriers get
    a shadow and a lit top; cones take Palette colours.
  - **Car:** a soft shadow (it slides away during a ramp hop), darker flanks round a lighter deck,
    a glass cockpit. Built in `car.gd` `_build_visuals()`.
  - **HUD (`hud.gd`):** readouts sit on translucent glass panels, so their text no longer needs a
    5 px outline (the main cause of the coarse look). New **mini map** (`scripts/minimap.gd`):
    north-up circuit, car arrow, pulsing next gate, start line; fed by `set_track` /
    `set_next_gate` / `set_car` from `game.gd`. The speed gauge has a blue -> gold -> red arc with
    a glowing tip in place of the needle that crossed the number; the boost meter is a pill; the
    pause button is a drawn icon; the countdown sits between the hint and the car instead of on
    the car; a vignette darkens the corners. In landscape the gauge moved down to the bottom edge.
  - **Thumb pads** are redrawn (glass disc, glowing ring and knob, thin chevrons). The gestures
    and thresholds are untouched.
  - **Menus** share one backdrop (`HudStyle.add_backdrop`): faint grid, a wash of blue and gold,
    darkened corners. Buttons and cards are unchanged.
  - **New `ui/hud_style.gd` (`HudStyle`)** holds the glass panel styles, glow and vignette
    textures, label styles, the backdrop and `feather()`.
  - **Sharpness:** 2D MSAA is not available in the Compatibility renderer (Godot warns "2D MSAA is
    not yet supported for GLES3") and `Polygon2D.antialiased` has no visible effect, so edges are
    smoothed with anti-aliased `Line2D` / `draw_line` / `draw_circle`, and solid polygons are
    traced with a thin anti-aliased line (`HudStyle.feather`). `project.godot` sets the clear
    colour to the navy background.
  - **Tests:** new `tests/track_test.gd` (108 checks: for each of the 9 tracks, even spacing, no
    over-tight bend, neither edge nor glow folds, gates / start slot / obstacles on the road).
    `tests/touch_test.gd` still passes 31/31. `tools/preview_track.py` mirrors the new math,
    gained the missing `t2` preset, and has an `all` mode that draws every level on one sheet
    (`docs/tracks_overview.png`).
  - Verified on Godot 4.7 with both tests and screenshots at phone resolution (860x1520, i.e. 2x)
    and 1280x720: countdown, race, boost, drift, pause, a Level 2 hairpin, the three obstacle
    levels and the four menus (`docs/screenshots/`). The Reddit wrapper was re-exported.
    **Not verified:** a real phone, Reddit itself, or the frame rate of the extra glow and
    anti-aliased lines on a slow phone.

- **Mobile interface: phone-sized layouts + twin thumb-pad controls.** *Why:* Reddit is mostly
  phones, and on a portrait phone the game was unusable: the single 1280x720 logical canvas shrank
  every label and button to about a third of its size, and the touch controls were stock
  `HSlider`s/`Button`s, which follow only one finger, so two axles could never be steered at once.
  - **`Layout` autoload (new `scripts/layout.gd`)** swaps the logical canvas with the window's
    shape: landscape keeps 1280x720, portrait uses 430x760 (roughly 1 logical px per CSS px on a
    phone). It exposes `portrait` / `touch` and a `changed` signal. `touch` is fixed on phones and
    otherwise follows the last device used (first touch shows the pads, a key press hides them).
  - **Touch controls rewritten (`scripts/touch_controls.gd`)** as two multi-touch thumb pads drawn
    in code, to the user's spec: left pad = front wheels, right pad = rear wheels; either pad up =
    accelerate (analog); both fully up = boost; one down = handbrake/drift; both down = brake then
    reverse. A pad re-centres under the thumb; the knob colour shows the active gesture. Replaces
    the two sliders + BOOST/GAS/REV/RESTART buttons. `InputState` gains `touch_handbrake`.
    *Interpretation to confirm on a device:* boost needs both pads at least 85% up (`BOOST_AT`), so
    two thumbs can still drive at part throttle without burning the meter.
  - **HUD (`scripts/hud.gd`)**: nodes are created once and placed by `_layout()`, re-run on
    `Layout.changed`. Portrait gets a compact top row, the best times under it, and a smaller gauge
    between the pads; results buttons stack vertically and modals narrow to fit. On touch there is
    a **pause button** (`ui_action("pause")`, handled in `game.gd`) and a two-line gesture hint that
    fades 8 s after GO. `speedometer.gd` now scales its text and arc with its size.
  - **Menus** (`main_menu.gd`, `instructions.gd`, `level_select.gd`, `leaderboard_ui.gd`) build in
    `_build()` and rebuild on `Layout.changed`: smaller titles, a 2x4 level grid, a `< Level N >`
    stepper on the leaderboard, touch wording on How to Play. **Quit** is hidden on web builds.
  - **Camera**: `car.gd` `camera_zoom_portrait` (0.82) pulls back a little on the narrow screen.
  - **Small fixes found on the way:** the next-gate arrow and the thumb pads no longer draw over
    the pause/results cards; How to Play's wheel diagrams use a light colour (black wheels were
    invisible on the navy background); the split-delta label no longer overlaps the BOOST caption;
    the best-time labels sit flush with the right edge.
  - **Desktop is otherwise unchanged** (same arrangement, keyboard hint stays up).
  - New **`tests/touch_test.gd`** (`.gdignore`d, not exported): a headless script that feeds real
    multi-touch events into the race scene. 31 checks pass: steering, dead zones, throttle, boost,
    drift, brake, finger bookkeeping, driving the car, pause, the portrait switch, menu rebuilds.
  - Verified on Godot 4.7: that test; native 430x760 screenshots of the race (idle and mid-gesture),
    pause, results, leaderboard and How to Play screens, plus the 1280x720 race and results; and the
    web export at 390x760 in a browser (menu, How to Play, level select, race HUD with pads — seen
    on the build just before the small fixes above; the final export was not re-opened).
    **Not verified:** feel on a real phone (pad size, thresholds, the 0.82 zoom), and the results
    card through a real finish (the screenshot bypassed `_finish()` to avoid writing a save).

- **Reddit (Devvit Web) wrapper — first slice of the "Game of the Day" hackathon port.** New
  `reddit/` folder (`.gdignore`d so Godot skips it): a Devvit Web app that runs this project's Web
  export inside a Reddit post. *Why:* the hackathon only accepts games running on Reddit via Devvit,
  built around a daily loop.
  - **CSP-safe engine loader.** Reddit's web view forbids inline `<script>`/`<style>`, which Godot's
    stock `index.html` relies on. `reddit/tools/export-godot.mjs` runs the headless **Web** export,
    copies only the engine files into `reddit/public/`, and lifts `GODOT_CONFIG` into
    `godot-config.js`; `public/game.html` + `src/client/game.ts` replace the stock shell (styled
    loader with a one-line controls hint). The export preset itself is unchanged (threads already off).
  - **Inline splash post** (`public/splash.html`, `src/client/splash.ts`): title, circuit number +
    date, an animated pivot/crab steering demo, your best / rank / streak, and a Drive button that
    opens the game in expanded mode. Uses the design-system colors and the bundled fonts.
  - **Daily server** (`src/server/daily.ts` + `index.ts`, Hono on Devvit): a day number from the UTC
    date, a per-day seed, a per-day best-time leaderboard (redis sorted set), a streak that only
    advances on the current day, plus a 00:00 UTC cron / install trigger / mod menu item that create
    the day's post. Rules are unit-tested (`npm test`, 8 tests).
  - **`window.FWS` bridge** for the game to read the daily data and post a time — **not wired into
    the Godot side yet**: the game still boots into the normal menu, and the per-day seed does not
    generate a track yet.
  - `reddit/tools/serve-local.ts` + `.claude/launch.json`: a local stand-in for Reddit's host (strict
    CSP + in-memory API).
  - Verified locally on Godot 4.7 / Node 22: export, type-check, tests and `devvit.json` schema all
    pass; under the strict-CSP local server the splash renders and the engine boots to the How to
    Play screen with no CSP errors; the API round-trip works. **Not yet uploaded to or tested on
    Reddit**, and the loader's progress bar was not observed moving (the test pane was hidden, which
    pauses the animation frames Godot reports progress on).

## 2026-06-24

- **Six new tracks (8 total) + an obstacle system.** Three more tight/twisty circuits (Levels 3-5,
  `TRACK_3/4/5` — data-only on the existing builder) and three **obstacle** tracks (Levels 6-8):
  - **Obstacle data model + builder:** a track may carry `"obstacles": [{type, t, offset, …}]` placed
    along the centerline (`t` = 0..1, `offset` = lateral px). `track_builder.gd` instantiates them
    under a new `Obstacles` node in `Main.tscn`; `tools/preview_track.py` draws obstacle markers
    (presets `t3`..`t8`).
  - **Cones** (`scenes/Cone.tscn` + `cone.gd`): **soft** (plow through → `car.hit_cone()` bleeds ~18%
    speed + scatters) or **solid** (a `StaticBody` you must avoid) via a `solid` flag.
  - **Swerve-walls:** short `StaticBody` barriers jutting alternately into the lane (inline in
    `track_builder.gd`) — weave through; reuses the car's wall collision.
  - **Ramps** (`scenes/Ramp.tscn` + `ramp.gd`): a fake **hop** — `car.jump()` scales the car up and
    drops all collision (layer+mask → 0) so it sails over cones/walls, then lands (collision restored
    + a thump). 2D has no real height, so it's an illusion + a traversal mechanic.
  - **Levels 6-8** = a **cone slalom**, a **wall chicane**, and a **ramp run** (hit the ramp to clear
    the cluster), on medium-width (130-135) roads; level select is now a 4×2 grid. Medal targets are
    **rough** (retune after a drive).
  - Verified on Godot 4.7: all 8 tracks build (previews fold-free; headless build of every level with
    correct obstacle counts; the three obstacle race scenes run clean) + harnesses confirm `hit_cone`
    (speed drop) and `jump` (collision drop → restore, no NaN).

- **Pivoted online play: real-time multiplayer → an online leaderboard (Appwrite).** Racing together
  proved impractical, so players now race the single-player time-trial **separately** and compete on a
  **shared per-level leaderboard**.
  - **`Leaderboard` autoload (`scripts/leaderboard.gd`)** — a small Appwrite REST client over
    `HTTPRequest`: `submit_score(name, level, time_ms)` + `fetch_top(level)` (Appwrite queries plus a
    client-side level-filter/time-sort safety net). Config IDs (endpoint/project/database/collection)
    sit at the top; `configured()` is false until they're filled, so the whole feature is a graceful
    no-op (with a friendly note) before setup / offline.
  - **Submit on finish (`game.gd`).** `_finish()` (single-player) uploads name + level + total time
    (ms) after recording the local result.
  - **Player name** persisted in `save.json` settings (`game_data.gd` `get/set_player_name`).
  - **Leaderboard screen (`scenes/Leaderboard.tscn` + `scripts/leaderboard_ui.gd`)** off a new
    **Leaderboard** menu button (which **replaces Multiplayer**): name field, Level 1/2 toggle, a
    ranked list (rank · name · time), Refresh/Back, and loading/empty/error/not-configured states.
  - **Multiplayer is hidden, not deleted** — `Net`/`Lobby`/car-spawn code remains but is unreachable;
    single-player and the wide track are untouched.
  - Backend setup is user-side (Appwrite console): a `scores` collection (name/level/time_ms) with
    role **Any** granted Create + Read, then paste the four IDs into `leaderboard.gd` (see README).
  - Verified on Godot 4.7: clean import; menu, the Leaderboard screen (shows the "not set up yet" note
    with blank config), and the race all run error-free.

- **Multiplayer in-race: cars spawn, sync, and bump.** Builds on the foundation below — you now see
  each other's car move in real time on the shared wide track and can trade paint.
  - **Per-peer car spawning (`game.gd`, `Main.tscn`).** `Main.tscn` drops the hardcoded `Car` for a
    `Cars` node; `game.gd` spawns cars dynamically (one in single-player, one per peer online). Online
    uses a small **handshake**: each client reports its race scene is ready, then the **server deals**
    one car per peer at a side-by-side **start grid** (`_grid_positions`) via a `call_local` RPC, so
    every peer builds the identical set. Each car gets `set_multiplayer_authority(pid)`, and only the
    local player's `Camera2D` is made current.
  - **Transform replication (`Car.tscn`, `car.gd`).** A `MultiplayerSynchronizer` on the car
    replicates `position`/`rotation`/`front_steer`/`rear_steer`/`boost_meter`/`_boosting` from the
    owner. `car.gd` `_physics_process` **early-returns for non-authority cars** (puppets just reflect
    the synced wheel angles) — a no-op in single-player.
  - **Bumping.** Cars are `CharacterBody2D`s on collision layer 1 (same as walls), so each car's
    `move_and_collide` already blocks against the others — the existing wall-impact branch handles the
    bounce. No new collision code.
  - **Per-player progress (`checkpoint.gd`, `game.gd`).** Checkpoints now pass the triggering body;
    online, each peer counts only its **own** car's gates (remote cars also trip the gate locally).
    The countdown waits until the local car has been dealt.
  - Verified on Godot 4.7: single-player race runs clean with the new spawn path; a two-instance
    `127.0.0.1` integration test had **both** peers spawn 2 cars and the client's copy of the host's
    car follow the host's moved position (sync confirmed), no script errors.
  - *Known gaps (next phases): the countdown isn't tightly synced, and the MP results buttons
    (Retry/Menu) and disconnect cleanup aren't wired yet.*

- **Multiplayer foundation (online host/join lobby + wide bump track).** First slice of online
  multiplayer — the networking spine, the lobby, and the shared track. *In-race car spawning / sync /
  bumping land in the next phases.*
  - **`Net` autoload (`scripts/net.gd`).** Owns the ENet/UDP peer and connection lifecycle:
    `host()`/`join()`/`leave()`, a server-authoritative player registry kept in sync via RPC, and
    signals (`player_list_changed`, `connection_failed`, `server_disconnected`, `start_race`). Listen-
    server model (host plays as peer 1). `DEFAULT_PORT = 24565`. With no peer, `is_multiplayer` is
    false and the game is exactly single-player. Registered in `project.godot` `[autoload]`.
  - **Lobby (`scenes/Lobby.tscn` + `scripts/lobby.gd`)** reached from a new **Multiplayer** button on
    the main menu: Host / Join (paste `address:port`), a live player list, and a host-only **Start
    Race** that drives every peer into the race together via `Net.start_race`.
  - **Wide MP track + shared race path.** New `TRACK_MP` in `game_data.gd` — Track 1's flowing loop
    but **road_width 180** (vs 100) so cars run side-by-side and trade paint — plus an `MP_RACE`
    config and a `Game.active_race()` helper. `game.gd` now loads `active_race()` (MP → the wide
    track; else the chosen level) and **skips medals/unlocks online**. `tools/preview_track.py` takes
    a preset arg (`t1`/`mp`).
  - Verified on Godot 4.7: clean import; a two-instance `127.0.0.1` smoke test had host + client both
    reach a 2-player roster (RPC sync works); MainMenu, Lobby, and the race scene all run error-free;
    the MP track previews with no folds.

## 2026-06-23

- **Fixed: keyboard boost (Shift) didn't fire.** `input_state.gd` read boost via
  `Input.is_physical_key_pressed(KEY_SHIFT)`, which is unreliable for **modifier** keys — so Shift
  never registered. Switched to `Input.is_key_pressed(KEY_SHIFT)` (catches **both** left & right
  Shift) and added **C** as a non-modifier fallback (helps on keyboards that ghost Shift+W+D).
  Hint/README/CLAUDE controls now read "Shift/C boost".

- **Boost mechanic + a responsiveness tweak.** New held **boost** for a burst of speed.
  - **Input:** **Shift** (desktop) or an on-screen **BOOST** button (above GAS in the touch column).
    `input_state.gd` merges them into `InputState.boost` (keyboard OR `touch_boost`); `touch_controls.gd`
    adds the gold BOOST button.
  - **Physics (`car.gd`):** holding boost (while not reversing) adds `boost_accel` of forward thrust and
    raises the forward-speed ceiling to `boost_speed_mult × max_speed`; on release the overspeed **bleeds
    off smoothly** (`boost_decel`) instead of snapping. It burns a **meter** (`boost_meter`, 0..1) that
    empties in `boost_duration` s and refills at `boost_recharge_rate`/s, with `boost_min_to_fire` to stop
    stutter-firing. Boosting also kicks up dust and dollies the camera out a touch (`boost_zoom_out`).
  - **HUD (`hud.gd`):** a **BOOST meter bar** above the speedometer (gold when usable, dimmed near empty);
    `game.gd` resets it to full at the start line and feeds it each frame. On-screen hint adds "Shift boost".
  - **Feel tweak:** `steer_sensitivity` 5.0 → **6.0** (snappier turn-in). *(Deeper physics taste-tuning still
    wants an in-editor drive — all values are `@export`.)*
  - Verified on Godot 4.7: clean import + race-scene run with no script errors, **plus** a scripted
    physics-step harness confirming the boost path (speed exceeds the base cap, meter depletes then
    recharges, overspeed bleeds off, no NaN).

- **Polish & feel: speed-sensitive camera + brake lights (`scripts/car.gd`).** Two self-contained
  game-feel systems added in the Polish phase (no mechanics changed, `game.gd` interface untouched).
  - **Speed-sensitive camera dolly.** The `$Camera2D` now eases **out** as forward speed approaches
    `max_speed` (down to `camera_zoom_at_top` × the rest zoom, default 0.78×) and back **in** when
    slow, so fast sections reveal more road ahead. New `@export`s on the Car: `camera_zoom_rest`
    (1.4, matches `Car.tscn`), `camera_zoom_at_top`, `camera_zoom_lerp` (ease rate). Updates the
    `zoom` channel only — the wall-impact shake keeps using `offset`, so they don't fight.
  - **Brake lights.** Two rear red `Polygon2D` lights (created in code in `_ready`, like the dust)
    light up while **braking** (reverse held above ~5 px/s forward) or **handbraking** — pure visual
    feedback, no new input.
  - Verified on Godot 4.7: clean headless import + a race-scene run through the countdown into
    RACING with no parse/script errors or NaN. Final zoom-curve taste is `@export`-tunable.

## 2026-06-22

- **Speedometer gauge + live lap delta (HUD).**
  - **Radial speedometer.** New `scripts/speedometer.gd` — the design-system `_draw()` gauge:
    a dark scrim disc, an inset background track arc, a **gold value arc + needle** that sweep
    with speed, tick marks, and a center numeric readout. Replaces the old `SPD 0` text label in
    `hud.gd`. `game.gd` sets its full scale to the level's `max_speed` (`set_speed_max`); the HUD
    feeds it each frame via the existing `set_speed`.
  - **Live split delta.** Passing a gate now pops a transient **+/- vs your best lap** readout
    (green = ahead, red = behind), fading after ~1.4 s. `game.gd` records each gate's time within
    the current lap (`_cur_splits`) and, when a lap becomes the session's best, stores it as the
    reference (`_best_splits`); `hud.gd` `show_delta()` renders it with `Palette.SUCCESS`/`DANGER`.
    (The reference is the best lap **this session**, so deltas start from lap 2.)
  - Verified on Godot 4.7: clean import + race scene run; a scripted 3-lap replay confirmed the
    split/delta path (18 gate passes → finish, correct cumulative best-lap splits, no errors).

## 2026-06-21

- **Applied the "Four Wheel Steer" design system** (from `Four Wheel Steer — Design System/godot/`).
  - **Installed the tokens:** copied `Palette.gd` and `four_wheel_steer_theme.tres` into
    `res://ui/`. `Palette` is now an **autoload** (color tokens for procedural drawing —
    `Palette.GOLD`, `Palette.TRACK`, …) and the theme is the **project-wide GUI default**
    (`project.godot` → `[gui] theme/custom`), so every Button/Panel/Slider/Label is styled.
    *(Fonts — Chakra Petch / Barlow — are intentionally not embedded; drop them in `res://ui/fonts/`
    and set the theme's Default Font to enable them. The game runs fine on Godot's default font.)*
  - **Buttons now use the design variants** via `theme_type_variation`: gold primary (Play, GAS,
    Resume, Next, Got it), blue `ButtonSecondary` (How to Play, Retry, REV), outline `ButtonGhost`
    (Settings, Back, Menu, Restart), red `ButtonDanger` (Quit). Menu/instructions/level-select
    backgrounds + titles use Palette `BG`/`GOLD`/`TEXT_MUTED`.
  - **Dialogs are real modals.** Settings (menu) and the Results/Pause overlays (HUD) are rebuilt
    as a dimming **scrim + centered `PanelModal` card** (`PanelContainer` that sizes to content),
    replacing the old fixed-size `Panel`s. Medal/accent colors come from `Palette.MEDAL_*`; the
    next-gate **HUD arrow** and "GO!" are gold; the speedo reads gold.
  - **World recolored to the palette's model:** the drivable surface is now the green `TRACK`
    token, the surrounding field is the same dark-navy `BG` as the menus (was green grass / grey
    road), the lane line is gold and the wall/limit line bright. The **car** is `BLUE` body /
    `GOLD` nose / near-black wheels; **checkpoint gates** are gold (next) / blue (cleared) /
    muted (pending). Touch **steering sliders** are tinted per axle (front = blue, rear = gold).
  - `tools/preview_track.py` colors updated to match (navy field / green road / gold lane).
  - **Bundled the fonts.** Added **Chakra Petch** (Bold) and **Barlow** (Regular) under `ui/fonts/`
    (Open Font License). The theme's **default font** is now Chakra Petch (display/UI/HUD); a new
    **`LabelBody`** type variation uses Barlow for body copy (menu subtitle, instructions text +
    footer set `theme_type_variation = "LabelBody"`). Marked the reference `Four Wheel Steer —
    Design System/` folder with **`.gdignore`** so its duplicate `Palette.gd`/theme aren't compiled
    into the game (the installed copies in `res://ui/` are the live ones).
  - Verified on Godot 4.7: clean headless import; MainMenu, Instructions, LevelSelect and the
    race scene all run error-free with the theme + Palette + fonts applied.

## 2026-06-20

- **How-to-play slide.** New `Instructions` screen (`scenes/Instructions.tscn` + `instructions.gd`)
  with little car diagrams showing the hook: independent front/rear steering, opposite axles = a
  tight pivot, same axles = sideways crab-walk. Shown automatically on **first launch** (tracked
  via `seen_instructions` in the save) and re-openable from a new **How to Play** button on the menu.
- **Lane stripes, gate restyle, export presets.**
  - Added a **dashed centre lane line** down the middle of the road (`track_builder.gd`).
  - **Gates no longer read as walls:** the checkpoint visual is now a thin line (collision box
    unchanged, so detection still works) and the pass-flash is toned down (`checkpoint.gd`).
    (Gates were never collision walls — verified the wall geometry has no cross-road segments;
    the "wall" was a gate caught mid-flash.)
  - Added **Web** and **Windows** export presets (`export_presets.cfg`) for sharing the game.

- **Fixed: menu buttons unresponsive ("can't start the game").** Removed the forced
  `input_devices/pointing/emulate_touch_from_mouse` project setting. Once the window became
  maximized, that setting routed every click through a mouse→touch→mouse round-trip whose
  coordinates no longer matched the scaled UI, so the menu buttons never received them. The menus
  and the on-screen touch controls are plain `Control` widgets that already work natively with the
  mouse (desktop) and touch (mobile, via the default emulate-mouse-from-touch), so the setting was
  both unnecessary and the cause.
- **Two tracks, portrait phone support, and engine-noise fix.**
  - **Tracks:** Level 1 is a new **wide, flowing intro** circuit (140px road, 6 gates); the tight
    twisty circuit is now **Level 2** (75px, 9 gates). Level 1 road width tuned 140 → **100px**
    (still wider/easier than L2). Levels 3–5 removed. `game_data.gd` holds
    `TRACK_1`/`TRACK_2` and each level references its own `track`; `game.gd` builds `lv["track"]`.
  - **Orientation:** phone now runs **portrait** (`window/handheld/orientation="portrait"`),
    desktop opens **maximized** (`window/size/mode=2`); stretch stays `canvas_items`/`expand` so the
    HUD adapts to either aspect.
  - **Fixed the engine sound continuing after the race finishes** (also during countdown/pause):
    `engine_audio.gd` now silences whenever the car's physics processing is off.
  - Verified in Godot 4.7: both tracks build (L1 6 gates / L2 9 gates), clean import/run.
- **Juice / game feel (roadmap #5).** Added **skid marks** laid by the rear wheels when drifting
  (handbrake or oversteer; pooled Line2Ds in a world-space `TireMarks` node), **dust** off the rear
  while sliding (`CPUParticles2D` on the Car), **screen shake** on wall impacts (decaying camera
  offset), a **gate scale-pop + flash** when a checkpoint is passed (`checkpoint.gd` `pop()`), and
  **3-2-1 countdown beeps + a GO tone** (new `beep.wav`/`go.wav` from `tools/generate_sfx.py`).
  Skid detection: handbrake always lays rubber; big oversteer (`|lateral| > 70`) also does. Verified
  in Godot 4.7 — skid marks generate on a handbrake drift, no NaN/errors through a full race.
- **Shorter lap.** Scaled the `TRACK` centerline to ~0.72 about its centroid (same twisty shape,
  ~¾ the length) so a 3-lap race isn't a slog; trimmed medal target times to match. Road width and
  speeds unchanged. Re-previewed clean (no folds), spawn still on-road, headless run clean.
- **Fixed car spawning off the track.** The start position was extrapolated in a straight line
  behind the start gate, which lands off-road where the track curves into the start (obvious on
  the narrow road). `track_builder.gd` now spawns the car **on a centerline sample** just behind
  the line (`START_BACK_SAMPLES`), so it's always on the road, facing along the track.
- **Tighter, faster, twistier circuit (tuning).** Redesigned the `TRACK` centerline in
  `game_data.gd` into a **brutally narrow** (`road_width` 320 → **75**, ~2.5× the car) and much
  curvier loop — a top straight plus esses down the right, an undulating bottom, and esses up the
  left (**9 gates**) — so steering is constant and you must brake for corners. Bumped per-level
  car speed (`max_speed` ~340–580 → **520–860**, accel to match) and eased the camera (`Car.tscn`
  `zoom` 1.6 → 1.4). Shape verified via `tools/preview_track.py`; clean headless import/run in
  Godot 4.7. Medal target times are rough — retune after a drive.
- **Real circuit + 3-lap races (replaces the open arena).** New **data-driven track system**:
  `scripts/track_builder.gd` builds the road band, kerb lines, wall colliders on both edges, and
  the checkpoint gates from a shared closed **centerline** (`game_data.gd` `TRACK`; preview it with
  `tools/preview_track.py`). `Main.tscn` drops the rectangular arena for a green background + a
  generated `Track`. Each level is now a **3-lap race**: gates hit in order, crossing the
  start/finish gate (gate 0) = one lap; `game.gd` tracks lap count + lap time + **best lap** (HUD
  shows `Lap x/3`, a lap timer, and best lap that flashes on a new best). Saves best total
  (medal/unlock) **and** best lap; medal targets are now 3-lap totals. Bigger map with the camera
  **zoomed in** (`Car.tscn` `zoom = 1.6`) — you see the road ahead, not the whole map. Verified in
  Godot 4.7: clean import/run + a lap-logic test (21 gate passes = 3 laps → finish).
- **Sim-ish car handling — rewrote the physics (`scripts/car.gd`).** Replaced the arcade port
  (kinematic yaw + averaged grip + global-damping handbrake) with a **dynamic dual-axle
  slip-angle bicycle model**: momentum/weight (`yaw_inertia`), steering that stiffens with speed
  (`high_speed_lock`), per-axle tyre grip you can **overdrive into a slide/spin** (`grip_accel`,
  `cornering_stiffness_front/rear`), and a handbrake that frees the **rear** (`handbrake_rear_grip`)
  for drifts. Drive is applied along the wheel directions so the four-wheel-steer **crab/pivot**
  hook still works; a low-speed blend to kinematic steering keeps parking stable. Per-level
  `max_speed`/`accel_force` and `game.gd`'s interface are unchanged. Removed the arcade-only
  exports (`tire_grip`, `drift_threshold`, `turn_speed_reduction`, `four_wheel_speed_reduction`).
  Verified in Godot 4.7: clean headless import + a scripted throttle/steer/tight-turn run with no
  NaN (speed bleeds correctly in corners). *Feel still needs an in-editor drive + tuning pass.*
- **Levels, progression, menus, pause, and audio (big update).** Turned the single endless
  time-trial into a structured game.
  - New autoload **`Game`** (`scripts/game_data.gd`): a 5-level table with rising top speed
    (340 → 580), distinct checkpoint layouts, and gold/silver/bronze target times; per-level
    best time + medal and level unlocks; master volume. Saved to `user://save.json` (replaces
    the old single `besttime.save`).
  - **Flow**: `MainMenu → LevelSelect → Race → Results (medal + Retry/Next/Menu)`. New
    `MainMenu.tscn`/`main_menu.gd` and `LevelSelect.tscn`/`level_select.gd`; main scene is now
    the menu.
  - **Race refactor** (`Main.tscn` + `game.gd`): checkpoints are spawned from the level data
    (no longer hardcoded), the car's `max_speed`/`accel_force` are set per level, a **3-2-1-GO
    countdown** gates the start, and there's a **manual pause** (Esc/P) — no fail state.
    Finishing awards a medal and unlocks the next level.
  - **HUD** (`hud.gd`): speedometer, an off-screen **next-checkpoint arrow** (screen angle =
    `world_angle − car.rotation`, so it works with the rotating camera), countdown text, and
    the Results + Pause panels (buttons emit a `ui_action` signal).
  - **Audio**: procedural WAV SFX generated by `tools/generate_sfx.py` into `audio/` — engine
    loop pitched by speed (`engine_audio.gd` on the Car), checkpoint chime, finish fanfare.
    Loads are guarded so the game still runs if audio is missing.
  - **Verified** in Godot 4.7: headless import + headless runs of MainMenu, LevelSelect, and
    the race scene are all error-free.
- **Driving feel tuned (`scripts/car.gd`).** Wheels turn faster (`steer_sensitivity` 2.5 → 5.0);
  higher straight-line top speed (`max_speed` 210 → 340, `accel_force` 200 → 300). Added a
  dynamic speed limit that bleeds speed off in turns: new exports `turn_speed_reduction` (0.25 =
  25% off for a normal one-axle turn) and `four_wheel_speed_reduction` (0.35 = 35% off when both
  axles steer / all four wheels turn), scaling smoothly with steering amount in
  `_speed_limit_factor()`. (Per user request — numbers chosen within the 20–30% / 35% guidance.)
- **Camera now rotates with the car (north-up heading-lock).** Set `ignore_rotation = false`
  on the Car's `Camera2D` (`scenes/Car.tscn`) so the car's front always points up on screen
  and the world rotates around it. Controls become forward-relative (W always drives "up").
  The HUD/touch controls are on `CanvasLayer`s, so they stay screen-aligned. (Per user request.)
- **Camera locked rigidly to the car.** Removed position smoothing from the Car's `Camera2D`
  (`scenes/Car.tscn`) so the camera is glued to the car with no follow-lag — the world scrolls
  and the car stays centered. (Replaced the earlier smoothed/floaty follow, per user request.)
- **Documentation process established.** Added `CLAUDE.md` with a rule to update docs after
  every major change, and created this changelog.
- **Initial build.** Godot 4 dual-axle steering car game:
  - `car.gd` — dual-wheel-steering physics ported from the browser version
    (`../game/CAR_PHYSICS_DOCUMENTATION.md` + `src/systems/physics.js`): per-axle force along
    each wheel's heading, lateral tire-grip, dynamic max steer (55° aligned / 45° opposed),
    reverse, 50% speed loss on wall hits.
  - `input_state.gd` — autoload merging keyboard and touch into one steering model.
  - Scenes: `Main` (arena, walls, 5 checkpoints, HUD, touch controls), `Car`, `Checkpoint`,
    `HUD`, `TouchControls`.
  - `game.gd` — checkpoint ordering, timer, finish, best-time persistence, restart.
  - Android-ready: landscape, `gl_compatibility` renderer, two bottom steering sliders +
    GAS/REV buttons, `export_presets.cfg`.
  - Verified running in Godot 4.7.
