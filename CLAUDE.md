# fourwd — project guide for Claude

**fourwd** (named Four Wheel Steer until 2026-11-21; this folder and the `4WD` repo keep their
names) is a Godot 4 (2D, top-down) car game where the player steers the **front and rear wheels
independently** (crab-walk when axles are aligned, tight pivot when opposed). Checkpoint
**time trial** with a five-wall-hits fail state, and it must run on **desktop and Android**.

Physics are a port of the user's earlier browser version in `../game`
(`CAR_PHYSICS_DOCUMENTATION.md`, `src/systems/physics.js`) — that folder is **read-only
reference; never modify it**.

## Documentation process (REQUIRED — follow on every session)

**After every major change, update the documentation before considering the task done.**

A change is **major** if it does any of:
- adds/removes/renames a scene or script,
- changes gameplay, physics, or controls (e.g. steering model, camera, win condition),
- changes project/config/export settings or how the game is run or built,
- changes the public API/behavior another script relies on.

When a change is major, in the same turn:
1. **`docs/CHANGELOG.md`** — add a dated entry: *what* changed and *why* (newest on top).
2. **`README.md`** — update if controls, how-to-run, or build steps changed.
3. **Doc-comments** — keep the `##` header comment on any script you touched accurate.
4. **`CLAUDE.md`** (this file) — update if a convention or project fact changed.

Trivial changes (typos, comment tweaks, tiny constant nudges) do **not** need a changelog
entry. When in doubt, add one — short is fine.

## Layout

- **Autoloads**: `Game` (`scripts/game_data.gd`) — level table, progress/save, medals, volume,
  scene navigation; `InputState` (`scripts/input_state.gd`) — merges keyboard + touch (real
  keys only: `is_real_key`);
  `Palette` (`ui/Palette.gd`) — design-system color tokens for procedural drawing; `Layout`
  (`scripts/layout.gd`) — picks the logical canvas from the window's shape (landscape 1280x720,
  portrait 430x760) and exposes `portrait` / `touch` + a `changed` signal; `Net`
  (`scripts/net.gd`) — ENet host/join (the **dormant/hidden** multiplayer; `is_multiplayer`
  false = plain single-player); `Reddit` (`scripts/reddit.gd`) — the link to the Devvit server
  when running inside a Reddit post (`is_available()` false elsewhere); `Leaderboard`
  (`scripts/leaderboard.gd`) — the online leaderboard: the Reddit server when `Reddit` is there
  (per-level boards + OVERALL), else Appwrite (per level; no-op until its IDs are filled);
  `MuteButton` (`scripts/mute_button.gd`) — the speaker button in the top-right corner of every
  screen. **Keep that corner free** on every screen (`MuteButton.RESERVED_*`, times its
  `size_scale`, which the race HUD shrinks on touch); `UiFeel`
  (`scripts/ui_feel.gd`) — every button presses in and clicks (a soft, quiet "tock" as it goes
  down, 2026-12-01, the user: "low volume satisfying"), a new screen's buttons fade in,
  the interface sounds (`sound()`), phone buzz (`buzz()`: a wall hit, a lost race and a boost;
  Settings' Vibration turns it off; in a Reddit post it goes through the page's `FWS.haptic`,
  `reddit/src/client/haptics.ts`, which also tries an iPhone's haptic tick by flipping a hidden
  switch: that moves the page's focus, so the flip holds the focus events back from the game and
  returns the focus at once, or the race auto-pauses on every boost, as it did on an iPad), buttons' keyboard keys (`bind_key()`); `Transition`
  (`scripts/transition.gd`) — the striped curtain between screens: **change scenes through
  `Game.goto_*` / `Transition.change_scene()`**, never `change_scene_to_file` in game code (pass
  `animate = false` for a redirect on the way in). It switches at once when headless.
- `ui/` — the **design system**: `fourwd_theme.tres` (the project-wide GUI theme, set
  in `project.godot` `[gui] theme/custom`), `Palette.gd` (color tokens, autoloaded),
  `hud_style.gd` (`HudStyle`, static helpers: raised `panel()` / sunk `inset()` / `chip()`
  styles, the tilted `tag()`, line icons via `icon()` (SVG path data), glow/vignette textures,
  label styles incl. `style_sticker()`, the menus' striped `add_backdrop()` (its stripes drift,
  timed by the clock so they run on across screens; the Reddit pages' CSS matches), `add_chequer()`,
  and `feather()` edge smoothing), `vector_mesh.gd` (`VectorMesh`: many flat shapes as one
  mesh, one draw call; see "Mind the draw calls"), and
  `fonts/` (Chakra Petch = default display face; Barlow = body, via the `LabelBody` variation).
  The reference kit lives in `Four Wheel Steer — Design System/` (marked `.gdignore` so Godot
  skips it; `res://ui/` holds the installed, compiled copies).
- `scenes/` — `MainMenu`, `Instructions` (How to Play, forced before the first race), `LevelSelect`, `Leaderboard`
  (online ranked times), `Lobby` (the hidden multiplayer host/join), `Main` (the race: deep-cobalt field
  + a generated green `Track` + gates + `Obstacles` + Car + HUD + touch), `Car`, `Checkpoint`,
  `Cone`/`Ramp` (obstacles), `HUD`, `TouchControls`. The car's look is drawn by `car_look.gd`
  (Car.tscn holds only the body, collision box and camera).
  **Main scene = `MainMenu.tscn`**. How to Play is **compulsory before the first race**
  (2026-11-29, the user; every device, Reddit too): `Game.start_level()` sends a player who has
  not seen it (`has_seen_instructions()`) there first, with `race_after_instructions` set, and
  its last card's LET'S DRIVE carries on to the race. **SKIP ALL** (every card but the last,
  key S) does the same at once, and a player who has finished a map is never sent there
  (2026-12-01, the user: "remember whether the user has completed a map"):
  `Game.has_completed_a_map()` = save.json's `completed_map` (set by `record_result` /
  `record_casual`; an older save with any level record counts) or `Reddit.has_raced` (the
  server's record: a best streak, a circuit in the career, or a time on the post), since a
  Reddit web view's own storage can be lost.
- `scripts/` — `car.gd` (physics; emits `wall_touched` once per new wall contact;
  `hit_boost_pad()`, the unused `hit_cone()` + `jump()`), `car_look.gd` (draws the car),
  `car_fx.gd` (sparks, crash burst, smoke, trails, speed lines and their sounds; the wall-scrape
  loop and sparks end by themselves within `STOP_FADE` s when the car's physics stops, as at
  game over or pause, or they ran on forever),
  `boost_pad.gd` (the track's boost pads), `game.gd` (race controller: countdown, lap logic,
  splits/delta, wall-hit count + game over, finish, pause), `leaderboard.gd` (`Leaderboard`
  autoload: Appwrite client), `leaderboard_ui.gd` (leaderboard screen), `avatar_badge.gd`
  (`AvatarBadge`: a player's round avatar or initial on board rows), `net.gd` (`Net` autoload:
  hidden multiplayer), `lobby.gd` (hidden host/join UI), `track_builder.gd` (waypoints → smooth
  centre line → road ribbon mesh/walls/gates, plus optional obstacles), `cone.gd`/`ramp.gd`
  (obstacles; unused since no level has any), `hud.gd` (HUD + results/game over/pause),
  `minimap.gd` (HUD mini map `_draw()`), `track_diagram.gd` (`TrackDiagram`: a whole circuit
  drawn for menus, used by Reddit's Today's Circuit screen),
  `speedometer.gd` (radial speed gauge `_draw()`), `checkpoint.gd`, `main_menu.gd`, `instructions.gd`,
  `level_select.gd` (on Reddit: Today's Circuit, the one daily level; elsewhere the level grid),
  `engine_audio.gd` (four engine loops crossfaded by rpm; silent until GO, the user,
  2026-12-01: no revving on the start lights, as before 2026-11-30; the loops are exactly
  0.5 s, every cycle alike, no noise, stored uncompressed: see "audio/" below),
  `touch_controls.gd` (multi-touch twin thumb pads; a real mouse works too),
  `layout.gd` (`Layout` autoload).
- `tests/` — `.gdignore`d (never exported). `touch_test.gd` feeds real multi-touch events into the
  race scene headlessly: `godot --headless --fixed-fps 60 --path . -s tests/touch_test.gd`. Run it
  after touching `touch_controls.gd`, `input_state.gd`, `layout.gd` or the HUD. `track_test.gd`
  checks every track's geometry (no folded edges, no over-tight bends, the road clear of itself,
  gates/start on the road): `godot --headless --path . -s tests/track_test.gd`. Run it after
  touching `track_builder.gd` or any `TRACK_n`. `rules_test.gd` checks the level table and the
  wall-hit limit by driving the real car into walls:
  `godot --headless --fixed-fps 60 --path . -s tests/rules_test.gd`. Run it after touching
  `game.gd`, the wall-contact code in `car.gd`, or `LEVELS`. `handling_test.gd` drives the real
  car on an open floor and checks the steering settles (wheels straight at once, no spinning on
  after letting go, no speed gained in a turn, the pivot still turns it, the car drives itself
  and a boost is one burst a press):
  `godot --headless --fixed-fps 60 --path . -s tests/handling_test.gd`. Run it after touching
  the steering, tyre or traction code in `car.gd`. `keys_test.gd` presses real keys through every
  screen and the race's overlays: `godot --headless --fixed-fps 60 --path . -s tests/keys_test.gd`.
  Run it after touching `ui_feel.gd` or any screen's buttons. `smooth_test.gd` drives the race
  at 144 frames to 60 physics steps a second and checks the drawn view moves every frame by an
  even amount, and that only the car and its camera are smoothed:
  `godot --headless --fixed-fps 144 --path . -s tests/smooth_test.gd` (the fps is the point).
  Run it after touching the car's children, its camera or the physics settings. `leaderboard_test.gd` checks the Reddit path
  against a stand-in server (boards, the results card and its next steps):
  `godot --headless --fixed-fps 60 --path . -s tests/leaderboard_test.gd` (keep the fixed fps:
  the rank roll is timed). Run it after touching `reddit.gd`, `leaderboard.gd` or the results
  card. `capture_screens.gd` regenerates
  `docs/screenshots/` (phone, an upright iPad's 820 x 1180, desktop); it needs a real window, so launch it only through `run_offscreen.ps1`
  (its own invisible desktop). Never start a capture window on the user's desktop, hidden or
  not: it takes keyboard focus and swallows their typing.
- `audio/` — SFX generated by `tools/generate_sfx.py` (the engine: a modelled V8 at four rpms,
  `engine_0..3.wav`, since 2026-11-30, the user: "a real car noise"; keep `ENGINE_RPMS` and
  `engine_audio.gd` `LAYER_RPMS` in step). **A loop must be a whole number of samples at 44.1
  and 48 kHz alike** (`LOOP_SECONDS` 0.5; rpms multiples of 240) and the same every time round
  (no noise, no random wobble), and its `.import` keeps `compress/mode=0`: the web build
  resamples it to the device's rate, and the user heard ticks "per second and also randomly"
  and an "air noise" on an iPad (2026-12-01). **A looping sound starts with `PRE_ROLL` (10 ms)
  of its own end** (`with_pre_roll`) and loops from `loop_begin` past it to its last sample
  (`engine_audio.gd`, `car_fx.gd`): a web build's copy of every sound has its first ~4 samples
  wrong (Godot's resampler starts from silence), and a loop from the start replayed them, a
  click each time round (2026-12-02, the user: "static clicking" still). `tools/preview_track.py` renders the track
  shape to a PNG (no editor needed). `tools/` is `.gdignore`d.
- **Daily circuits** (2026-11-27, the user: a new track every day, "seven different difficulty
  levels ... in increasing order, no repeats"): `tools/daily_tracks.gd` generates them ahead of
  time into `data/daily_tracks.json` (the game's, exported via the presets' `include_filter`
  `data/*.json`) and `reddit/src/server/daily-tracks.ts` (the server's); never edit either by
  hand. 735 days from Daily Circuit #1 (to Nov 2028). Day n's tier is its weekday (Monday 1 ...
  Sunday 7): the hand-made level of that weekday's road width / top speed / drive, plus a lap
  length band and features (`TIERS`: sweeps, hairpin tongues, esses; Monday got a shallow
  tongue on 2026-11-30, the user: "today's is very easy", and every Monday was made again with
  `--tier 1` + `--merge --onto-bank`). A candidate is kept only
  if it passes track_test's geometry checks (with `ROAD_GAP` px of grass between road parts) and
  a bot laps it with no wall hit; the bot's lap sets its medals (+10/+40/+80%). Seeds are fixed
  per day, so reruns give the same circuits. README "The daily circuits" has the commands (run
  ranges in parallel, then `--merge`). In the game the day's circuit sits in `Game.DAILY_SLOT`
  (slot 7, after the seven levels; `Game.daily_index()` loads it), id `DAILY_ID_BASE` (1000) +
  day.
- `reddit/` — the **Devvit Web** app for Reddit's "Game of the Day" hackathon (deadline
  2026-12-09 07:30 IST). `.gdignore`d. It ships the **Web export** of this project inside a Reddit
  post: `public/` (splash + game pages, generated engine files), `src/client` (web view TS),
  `src/server` (Hono: daily seed / leaderboard / streak on Devvit redis), `src/shared` (API types),
  `tools/` (`export-godot.mjs`, `build.mjs`, `serve-local.ts`). Reddit's CSP forbids inline
  script/style, so never ship Godot's stock `index.html`, and never call `JavaScriptBridge.eval`;
  talk to the page through `JavaScriptBridge.get_interface("FWS")`. After changing the Godot
  project, re-run `npm run export:godot` in `reddit/`. See README "Run it on Reddit". Godot 4.7 on this machine finishes `--import` / `--export-release` and then hangs on exit
  (2026-11-22); the export script stops it after a grace period, so run any manual import/export
  under a `timeout`.
  The engine ships as `index.wasm.gz`, unzipped and cached in the browser by
  `src/client/engine-files.ts`; keep the plain `index.wasm` too (the fallback). The page also
  silences the engine's audio while hidden (`src/client/background-audio.ts`; 2026-11-30, the
  user: it played on after the phone's home button), and on phones and tablets runs the engine
  at most once per 9 ms (`src/client/frame-cap.ts`: a 120 Hz screen draws an even 60; 2026-11-30,
  the user: frame drops). `export-godot.mjs` patches Godot's audio worklet to ask the
  main-thread mixer for audio in batches (it mixes only silence: every sound is a WAV played as
  a Web Audio sample, Godot's web default; **keep every sound a WAV sample**, or batching would
  starve it); the export stops if the worklet's code changes. It also patches Godot's
  `index.js` (`LOOP_NATIVELY`) so a looping sample loops on Web Audio's own `loop`: Godot's web
  build restarted it from the main thread's "ended" event, a gap each time round (2026-12-01,
  the user: the engine broke "every second"; its loops are ~1 s), from the sound's
  `loop_begin` to its end (`loopStart` / `loopEnd`; the lead-in above), and (`GLIDE`) so a sound's
  volume glides to a new level over ~12 ms: Godot's web build jumped the browser's gain at once
  (2026-12-02). To hear what the web build really plays, record its output in Edge (CDP,
  `--mute-audio`, a ScriptProcessor tapped beside the destination) and look for jumps in the
  wave's second difference: that is how the lead-in bug was found. The page also keeps
  volume and media keys from the engine (`src/client/key-filter.ts`). The engine is cached
  under a hash of the engine alone (`ENGINE_VERSION`) and `index.pck` under a hash of the game
  (`GAME_VERSION`) (2026-11-30, the user: "the loading time has increased by a lot"). **That
  split saves nothing on Reddit:** Reddit serves each app version from its own web address
  (`{slug}-{location}-{version}-webview.devvit.net`, per Devvit's protos) and the Cache API
  belongs to one address, so the first open after every upload downloads it all again (~7 MB; ~11 MB with Godot's own engine)
  (2026-12-01, the user: "the loading time has increased again"; the second open is cached).
  So **the engine is our own, smaller build** (2026-12-01, the user: yes, "but it should not
  change the frames, resolution or quality"): `reddit/tools/build-engine.mjs` (`npm run
  build:engine`) builds Godot 4.7's web template from source exactly as Godot's official one
  (Emscripten 4.0.20, `production=yes`, no threads) minus 3D, 2D navigation, the advanced GUI
  nodes and every module not in its `KEEP` list (GDScript, FreeType, text_server_adv, SVG, WebP,
  2D physics, multiplayer, ENet); wasm 37.7 -> 24.4 MB, gz 9.7 -> 6.1 MB. It goes to the
  git-ignored `reddit/engine/web_nothreads_release.zip`, which the Web preset names as
  `custom_template/release`; the toolchain lives outside the repo (README "A slimmer engine").
  **A class or module left out fails only in the browser** (the editor and the headless tests
  have everything): before using a new node, resource or module type in a script or scene,
  check it is in the build, and add it to `KEEP` (or drop a `disable_*` switch) and rebuild if
  not. Keep the first screen light: the menus must not
  `preload` the race (`game.gd` pulls in the car; it cost ~0.4 s natively on Today's Circuit).
- `docs/CHANGELOG.md` — running history of changes. `docs/TODO.md` — the hackathon to-do list
  (tick items off as they land; the user's own direction for the daily maps is still to come).
  `docs/DEVPOST.md` — the draft submission text. `reddit/README.md` — player-facing first.
- **Git**: tracked at https://github.com/sainishant-b/4WD (public, branch `main`). Old exported
  builds in the root (`Four Wheel Steer.*`, `fourwd.*`), `.godot/`, `.claude/`, `node_modules` and the
  generated web build in `reddit/public` are git-ignored; commit source, docs and tests only.
- Flow: `MainMenu → LevelSelect → Main (race) → Results`. Each race is a circuit built from the
  level's own `track` (`game_data.gd` `TRACK_1`..`TRACK_7`). **7 levels, one per weekday**
  (the user's design, 2026-11-20): L1 Monday (easiest, flowing) ... L7 Sunday (hardest); L4-7
  are hairpin/switchback circuits. Laps are ~7-12k px (grown ~50% that day; keep new maps in
  that range). **Two modes** (the user's design): **ranked** = ONE lap + five strikes, the only
  times that get medals, unlock levels and go to any leaderboard; **casual** (`Game.casual`,
  `Game.goto_casual()`) = THREE laps, every map open, no wall-hit limit, just the time, kept as
  `casual_best` in `save.json`, never online (no casual board: the user chose that). Casual has
  a **car speed** pick (2026-11-27, the user: "easy/medium/hard", casual only "for now, no
  board"): `Game.casual_speed` (saved in settings), `SPEED_FACTORS` 0.8 / 1 / 1.25, applied by
  `car.gd` `scale_speed()` (top speed, drive, boost and pads x k, drag / k: same time to cruise);
  bests per speed (MEDIUM in the old `casual_best` / `casual_lap` keys, `_easy` / `_hard`
  added). Ranked races never change speed. Anything driving a casual race for a fixed result
  (the daily generator's bot, the screenshot script) sets `casual_speed` to MEDIUM itself. The user removed the
  obstacle levels and all ramps/walls from the maps on 2026-11-17; **don't add obstacles back
  without asking**. The obstacle code is dormant: a track dict may still carry
  `"obstacles": [{type:"cone"|"wall"|"ramp", t, offset, …}]`, which `track_builder.gd` would build
  under `Main`'s `Obstacles` node. Medal targets are rough (set from a bot lap).
- **Boost pads** (the user asked, 2026-11-22: "arrow marks" that speed the car; not obstacles,
  nothing blocks the car). A track dict lists `"boost_pads": [fraction, ...]`, fractions of the
  way round the centre line. Put them at the start of the longer straights:
  `tests/track_test.gd` wants each on the road, 80+ px from a gate, with 450 px after it and no
  bend tighter than 190 px. Stunt ramps that flipped the car were added the same day and the
  user had them removed on 2026-11-23 ("remove the car flipping board"); don't bring them back
  without asking. No numbers on the gates either (removed 2026-11-23, the user asked).
- **Five strikes** (the user's rule; three until 2026-11-21, raised because the game was too
  hard): each new wall touch in a race is counted; touches 1-4 warn, touch 5
  (`Game.MAX_WALL_TOUCHES`, in `game_data.gd` so the menus need not load the race) is GAME OVER
  with nothing saved. How to Play and the level screen read the number from that constant. `car.gd` merges a scrape or bounce into one touch. Single-player
  only.
- **Reddit = a new circuit every day** (the user asked): inside a Reddit post the level screen
  shows only the post's day's generated circuit, with ◀ ▶ stepping to earlier ones (`Game.daily_index()`, from `Reddit.day` /
  `Reddit.daily_level_id`) with its diagram, "WEEKDAY · DIFFICULTY n/7" and DRIVE (ranked), and
  `Game.has_next_level()` is false; its CASUAL button opens the casual grid (the seven
  hand-made maps, Next works). **Earlier days are raced from the same card** (2026-12-03, the
  user: "play the previous maps inside the games itself instead of going to a difference
  post"): ◀ ▶ round the tag "DAY n · d MON" step `Game.shown_day` (0 = the post's day) back to
  Daily Circuit #1 and forward to today (`Reddit.current_day`, from `/api/init`'s `currentDay`),
  never a future day; the title says TODAY'S CIRCUIT / PAST CIRCUIT, and the results card,
  share text and leaderboard's DAY tab name the day (COMMENT is hidden for a day that is not
  the post's, which has its own times thread). The ranked level progression is for desktop/Android. The day's
  circuit is `levelOfDay` in `reddit/src/server/daily.ts` (1000 + day; past the bank, the
  hand-made level of the UTC weekday; day 1 was a Monday), and the server files a run under its
  circuit's day (`runDayOf`: 1000 + day; any day up to today, `/api/leaderboard` takes `&day=`,
  `askedDay`), on that day's board and week points, and extends the streak only for today's
  circuit. Its board keys carry a tag (`BOARD_TAG` in `daily.ts`: `daily2:`
  since 2026-11-30; `daily:`, `auto:`, `grip:`, `wide:`, `1lap:` before) so times from older tracks or
  older car physics never mix in; change the tag whenever the circuits or the car's speed
  change for everyone.
  **The server only takes believable times** (2026-11-30): nothing under half the day's gold
  (`FLOOR_OF_GOLD`, `minTimeOf()` in `daily.ts`; the medal times come from `daily-tracks.ts`,
  whose rows are `[tier, speed, road, gold, silver, bronze, waypoints]`). It also keeps each
  player's record (circuits raced, best medal per circuit, days and weeks won; wins are counted
  by `tallyDay` when the next day's post goes up), and the pinned times thread on each new post
  recalls the day before's podium (and on a Monday last week's champions) as u/name.
  The post's splash shows the week (Monday to Sunday, a past day opens its post) and that
  record.
  **The day's post is made by the `daily-post` cron every hour at a minute past** (`devvit.json`
  `1 * * * *`; 2026-12-03, the user: "the game did not post todays track"): one run at 00:00 UTC
  was a single chance on the day boundary, and a day went by with no post and no trace.
  `ensureDailyPost` posts only when `daypost:{day}` is empty, so the extra runs do nothing.
  Never move it back to one run a day or onto the hour. Installing or upgrading the app
  (`onAppUpgrade`) also posts it if missing, so a deploy puts a missed day right. Each post made
  is logged (`devvit logs fourwd_dev --since 1d`, a `[DEBUG]` line); a moderator can also post
  it from the subreddit's menu ("Post today's Daily Circuit").
  The game opens straight on Today's Circuit there (`main_menu.gd`, once per load via
  `Reddit.start_handled`); How to Play is behind its button, and in front of a player's first
  race only. The post's splash
  draws today's circuit from `/api/init`'s `today` outline (`reddit/src/server/circuit-shape.ts`:
  the game's own centre line, spline and eased bends, from the day's waypoints; without the
  easing the hard days drew spikes, the user: "janky"), or a hand-made level's from
  `reddit/src/client/tracks.ts`, generated from the game by `reddit/tools/track-shapes.gd` (run
  by `npm run export:godot`); never edit it by hand.
- **Levels have permanent ids** (`LEVELS[i]["id"]`, `Game.level_id()`; a daily circuit's is 1000 +
  its day): `save.json` records and the leaderboard are keyed by id, not slot, so reordering levels never moves a time to another track.
  A new track takes the next unused id; never renumber. A reshaped track gets a new id too (the
  seven maps are 17-23 since their roads widened on 2026-11-22; 0-16 are retired). A level is unlocked when the level before
  it has a best time (`Game.is_unlocked`); nothing else is stored. Progress (best time + best lap
  + medal per id, and the last finished ranked run's time at each gate, `last_splits`: the race
  pops +/- against it at every gate; casual compares against the race's best lap) saves to `user://save.json` (read from an earlier project name's folder via
  `OLD_NAMES` in `game_data.gd` when the new one has none; add the old name there on any rename). Mobile turns with the phone (`window/handheld/orientation=6`, sensor; Godot 4 wants
  the number, a string reads as 0 = landscape), desktop **maximized**.
- **Online leaderboard** (the way to compete now): `MainMenu → Leaderboard`. Finishing a race
  (`game.gd` `_finish`, single-player) calls `Leaderboard.submit_score(name, level_id, time_ms)`;
  the screen shows ranked times via `Leaderboard.fetch_top(level_id | Leaderboard.OVERALL)`.
  On Reddit the boards are **WEEK** (`Leaderboard.WEEK`, keep it first) and **TODAY**
  (`Leaderboard.DAY`). WEEK is the week's championship (2026-11-27; the user picked it after
  asking how other daily games rank, e.g. Trackmania's Track of the Day): each day's top 10
  score `WEEK_POINTS` 25-18-15-12-10-8-6-4-2-1, Monday to Sunday, most points first, more wins
  breaking a tie; worked out from the day boards when read (`readWeekBoard` in `daily.ts`). It
  replaced OVERALL (the sum of bests on all levels) and the per-level boards, which a new
  circuit every day left with nothing to add. `LEVEL_IDS` in `daily.ts` must still match
  `LEVELS[i].id` (the fallback past the bank).
  On Reddit the results card waits for `Leaderboard.run_recorded` and shows the day rank, streak
  and a countdown (`nextCircuitInMs` from the server); its gold button is Leaderboard -> TODAY.
  **Streak flair is opt-in only** (`reddit/src/server/flair.ts`, the card's toggle): never set a
  player's flair without their tap, and always put their own flair back when it goes off.
  **The card's next steps** (2026-11-25, from Reddit's hackathon guide; the user chose to let
  players add their own words): SHARE (Reddit's share sheet), COMMENT, JOIN r/<sub>, and LOG IN
  TO RANK when logged out (`showLoginPrompt`; the run is kept in `localStorage` and posted after
  the reload). Devvit's rules for acting as a user apply: only from the player's own tap, a
  label that says exactly what happens, each a separate choice, never needed to play. COMMENT
  only opens the page's HTML sheet (`game.ts`), which shows the exact text and account and posts
  only on confirm; a plain time goes as a reply under the app's pinned times thread
  (`reddit/src/server/social.ts`), the player's own words make it top-level. Until Reddit
  approves the app, user actions post from the app account, so the server adds "— u/name".
  `devvit.json` has a `_direct_launch` entry (`game.html`) for Reddit's game lists.
  **Avatars**: board rows carry the player's snoovatar URL (`reddit/src/server/avatars.ts`,
  cached a day; Reddit-hosted https only). The page crops it to a 96 px PNG for Godot
  (`FWS.avatar`, `src/client/avatar-image.ts`); a test script must not name `AvatarBadge`
  (it uses the `Reddit` autoload, unknown at a `-s` script's compile time).
  Elsewhere the backend is **Appwrite** (IDs pasted into `leaderboard.gd`; name in `save.json`).
- **Difficulty rises across levels** (the user asked): Levels 1-2 stay as they are; from Level 3
  on each level has a narrower road and a higher top speed than the one before. Keep that
  ordering when tuning or adding levels.
- **Multiplayer is HIDDEN/dormant** (no menu entry). The code still works if revived: `Lobby` →
  `Net.host/join` → `Main` with `Game.active_race()` racing the wide `TRACK_MP`, the server dealing
  one `CharacterBody2D`-per-peer (each with a `MultiplayerSynchronizer`; layer-1 collision = bumping),
  and `car.gd` simulating only the authority's car. Port `24565`; playit.gg tunnel for internet.

## Controls

**The car drives itself** (auto-gas, 2026-11-25; the user: the same experience on desktop and
mobile "so the leaderboard is actually fair"): no throttle, brake, drift or reverse on any
device. Keyboard and pads match key for arm; never give one device a control the other lacks.
Desktop: **A/D** front wheels · **←/→** rear wheels · **W** or **↑** boost (one burst a press) ·
**Esc/P** pause · **R** restart (the HUD's restart chip; also the RESTART under a stuck car) · **H** hide/show the race HUD's controls legend
(saved). **Every button has a key** (2026-11-29, the user: keys for the menus, "restart,
continue and everything else"): `UiFeel.bind_key(button, keys, alt_keys)` presses it like a
click and sticks a small key cap on its top-right corner (hidden on touch). Conventions: Enter =
the gold primary (Play, DRIVE, Next, Leaderboard, NEXT card), Esc = back / close / resume, R =
retry / restart / refresh, M = menu, a letter for the rest (C Casual, L Leaderboard, H How to
Play, S Settings, Q Quit, E / M / H speeds, U the mute button on every screen), 1-7 levels,
Left / Right boards (the leaderboard's real < > buttons, `bind_key(..., show_cap = false)`),
cards, and the days on Today's Circuit (its ◀ ▶, also no cap). A dialog (`UiFeel.MODAL_GROUP`: Pause, Results, Settings) shadows the keys behind
it, except a button in `UiFeel.ANYWHERE_GROUP` (the mute button, drawn above them). R mid-race
presses the HUD's restart chip (2026-12-02, the user: "a button to restart without clicking
escape during the race"; until then R did nothing mid-race but on the pause menu or a stuck
car). **Only a real key acts** (2026-12-02, the user: "the car is turning using my volume
buttons ... make sure only the assigned key perform actions on all platforms"): a key event
whose own key is a volume / media / browser / launch key does nothing, whatever place on the
keyboard it claims (`InputState.is_real_key`; Godot's web build read "AudioVolumeUp" as the A
key). Check it in any new key handler. Reddit's acting-as-the-player
buttons (SHARE, COMMENT, JOIN, LOG IN, flair) take no key, only a click. Give any new button a
key, and run `tests/keys_test.gd` after touching one.
Wide keyboard HUD: mini map bottom-left, legend bottom-right; touch layouts keep the mini map
up top (the bottom corners are the pads') and show **no legend in a race** (the user: it
covered the road). The Reddit loading screen draws the same legend in HTML
(`reddit/src/client/game.ts`, pads as SVG in `padIcon`); keep it in step with
`KEYBOARD_LEGEND` / `TOUCH_LEGEND`. The in-race keyboard strip and the How to Play legend both
come from `HudStyle.controls_legend()`; change the controls there too. On touch, every pad icon
is `HudStyle.pad_icon()`, a small copy of the real pad (its three keys, the idle steering keys
washed red for FRONT / gold for REAR, the one to press lit); keep it looking like
`touch_controls.gd`'s pads.
Touch (phones, incl. the Reddit web view): two thumb pads — **left** = front wheels, **right**
= rear wheels (press the left/right keys) · the **BOOST** key on top of either pad = boost · **II**
button = pause · the round-arrow chip beside it = restart (the RESTART button under a stuck car too). This scheme is the user's own design; don't
change it without asking. **Settings' "Swap front and rear steering"** (2026-12-01, the user;
off by default, `Game.is_axles_swapped()`, saved as `swap_axles`) trades the axles over on
every device at once: A / D steer the rear and Left / Right the front (`InputState`), the
right pad becomes the red FRONT pad and the left the gold REAR (`touch_controls.gd`
`_apply_axles()`: a pad's colour follows its axle, so the touch legends never change), and
keyboard key caps in the legends and How to Play go through `HudStyle.axle_key()`
(`HudStyle.axles_swapped`, kept in step by Game). The Reddit loading screen's HTML legend
cannot know the setting and always shows the default. The pads are **fixed buttons, not joysticks** (2026-11-25, the user:
they must "stay at a place" and be pressed): they sit still in the bottom corners and a finger
presses the arm it is on, read from the pad's centre (`pressed_at()`), never from where it
landed; on the seam under BOOST it presses both. Don't make them follow the thumb again.
Each pad is **three big keys that touch, no ring** (2026-11-30, the user: "remove the circle
and make them so big that they touch each other, two buttons left right and one on top of
them"): steer left / right side by side (`KEY_W` x `KEY_H`, 90 x 86) and BOOST across the top
of both (`BOOST_H` 62), `GAP` 4 px apart, a 184 x 152 block. Don't bring the ring back without
asking. The pads are lifted `BOTTOM_MARGIN` off the bottom edge
(the user, 2026-11-25: bigger, "a bit higher up so it is easier to press"); a press reaches
the car on the next physics step (published at once, merged again in `InputState`'s
`_physics_process`), keep it that way (the user felt the old two-frame lag).
**Boost** is one burst a press (`boost_time`), then the meter refills (`boost_recharge`);
holding never fires another (the user: "one boost for one stretch"). The touch BOOST key is
gold only while a boost is ready: it empties the moment one fires and its gold drains with the
burn (2026-11-30, the user: a press looked ignored while it stayed gold).
**Stuck**: with no reverse, `game.gd` brings up RESTART after `STUCK_TIME` s under
`STUCK_SPEED`. **Leaving mid-race** (another app or tab, a click outside) pauses the race
(`Game.auto_pause`; the screenshot script turns it off); a lost focus waits `game.gd`
`FOCUS_GRACE` (0.2 s) and is forgiven if it comes back, the app going to the background
pauses at once. **The start is bare** (2026-11-29,
the user: "very crowded during the start, only keep the map timer and start signal"): through
the countdown only the timer bar, mini map and start lights show; `hud.gd` `_readouts` (wall
hits, speedometer, boost meter) fade in on GO. No best-time panel in a race and no moves hint
under the car (both removed that day); don't add readouts to the start.

## Conventions

- Godot 4.x, GDScript with tabs for indentation; type hints where practical.
- Car convention: `rotation = 0` points **up**; forward = `Vector2.from_angle(rotation - PI/2)`.
- **A tyre touching the white limit line is a wall hit** (the user asked): the car's collision
  box (`Car.tscn`, 38 x 60) covers the drawn tyres, and the limit line sits wholly outside the
  road so its inner edge is the wall. Keep the box matched to the car's drawing.
  **The tyres must show against the road** (2026-12-02, the user: a friend could not tell the
  dark tyres from the dark road; a cream ring round each tyre was tried and the user preferred
  a lighter road): the near-black tyres are ~3:1 or more against every band of the asphalt
  (`Palette.ROAD`, `ROAD_EDGE`, `ROAD_CROWN`). Don't darken the road back.
- **Keep the car planted** (the user found it drifted into walls): `car.gd` `traction` pulls the
  sideways slide toward the wheels' no-slip motion (30/s); grip 1400, rear stiffer than front. Don't
  loosen these without asking. There is no handbrake / drift any more (2026-11-25).
- **No oversteer** (2026-11-23, the user: "the car over steers, the wheels are not coming back to
  0 degrees fast enough"): the wheels centre at `steer_return` (14 rad/s, faster than turn-in),
  `yaw_hold` (20/s) stops the car spinning on once they are straight,
  `traction` turns the velocity without changing its size (a turn must never add speed), and the
  lock shrinks by the cruising speed (`lock_factor()`).
  `tests/handling_test.gd` guards it; don't undo any of these without asking.
- **Speed builds gradually** (the user: it hit full speed instantly on a phone): the per-level
  `accel_force`, `rolling_resistance`, `drag` and `boost_accel` were cut to 0.4x on 2026-11-21
  (same cruising speed, ~3 s to reach it). Scale drive and resistance
  together to change how fast it builds without moving the top speed; don't make it snappier
  without asking. **Slower and wider for phones** (2026-11-22, the user): speeds x0.8 (drive and
  `boost_accel` x0.8, `drag` / 0.8, so it builds as gradually) and roads x1.3; don't speed the
  cars up or narrow the roads without asking.
- **Touch mode** (`Layout.touch`, shows the pads): phones always; elsewhere a touchscreen browser
  at start or any touch turns it on, a key press turns it off. A mouse never turns it on
  (2026-12-01, the user: keyboard mode on a computer in Reddit's phone-shaped "Mobile" frame;
  a click there used to bring up the pads); `Layout.computer` (no phone, no touchscreen) is
  what the "pick Desktop" hints read. Ignore mouse events with `device == InputEvent.DEVICE_ID_EMULATION` (copied from
  touches) anywhere a mouse is handled, or a touch counts twice.
- Tunable feel lives in `@export` vars on the Car node (mirrors the original physics constants).
- **Track waypoints are a guide, not the exact road.** `TrackBuilder.centerline()` splines them
  (centripetal Catmull-Rom), resamples to 10 px, and relaxes any bend tighter than half the road
  width + `BEND_MARGIN`, so an edge can never fold over itself. Anything placed on the track
  (gates, obstacles, the start slot, the mini map) must use that centre line, not the raw
  waypoints. `tools/preview_track.py` and `reddit/src/server/circuit-shape.ts` (the splash)
  mirror the math; keep them in step. The easing (`_relax`) re-measures only where points moved
  (same line, ~7x faster than every point every pass), and `centerline()` keeps the last few
  results (`_lines`): the circuit picture, the race and its mini map share one.
- **Every screen must work in both layouts.** Menu screens build their UI in `_build()` and
  rebuild on `Layout.changed` (`Layout.clear(self)` then `_build()`); the HUD creates nodes once
  and re-places them in `_layout()`. Branch on `Layout.portrait` for sizes and on `Layout.touch`
  for wording/controls. A portrait screen is at least 430x760 logical px
  (`Layout.PORTRAIT_CONTENT_WIDTH` = 398 is the safe content width). Godot's stock Controls follow
  one pointer only, so anything needing two fingers must read `InputEventScreenTouch`/`Drag`.
- **The race is a night circuit** (2026-11-22; the user asked for an art style, "minimalist or very
  stylish", and left the pick to Claude): slate asphalt (`Palette.ROAD*`, lightened 2026-12-02), glowing limit lines,
  lamps with warm light pools (`Palette.LAMP`), tyre stacks, a grandstand and gantry at the start,
  an open-wheel racer with headlights and underglow. Glows are additive sprites/lines
  (`CanvasItemMaterial.BLEND_MODE_ADD`), never a WorldEnvironment (the Compatibility renderer has
  no 2D glow). The menus' maps keep `Palette.TRACK` green.
- **Styling = design system, theme "Cobalt & Sun"** (the user's pick, 2026-11-20): striped cobalt
  backdrop, cream cards, sun-gold primary, red-orange `POP`, and a deep navy `INK` outline + hard
  lip on every raised thing. UI is built in code; don't hardcode colors. Pull procedural colors
  from `Palette.*` and let the project theme style Controls. `Palette.TEXT` is dark ink for text
  on cream; text straight on the backdrop or the track uses `TEXT_LIGHT`/`TEXT_LIGHT_MUTED`. For
  button intent use `theme_type_variation`: `""`/gold = primary, `ButtonSecondary` = red-orange,
  `ButtonGhost` = cream, `ButtonDanger` = red. Dialogs use the scrim + centered `PanelContainer`
  (`PanelModal`) pattern, as wide as `Layout.dialog_width()` (pause, results, Settings; 2026-12-01,
  the user: "make the pause menu wider on all platform"); gold or medal-coloured words on cream
  use `HudStyle.style_sticker()`. A slider is `HudStyle.labelled_slider()` (its raised knob), and
  a screen's Back sits under its content's left edge (the level grids, How to Play), not alone
  in a corner.
- **Instructions are bold and visual** (the user asked twice): How to Play is pictures + key caps
  / pad icons + one or two words each, no sentences. It is step-through cards (2026-11-29, the
  user picked it): one control a card with a moving car demo (posed from a clock, nodes moved,
  nothing redrawn), then TIPS (front + rear = tighter turn; turning slows you) and RULES. Controls are shown as key caps / pad icons
  (`HudStyle.cap()`, `pad_icon()`, `controls_legend()`), not as a sentence. Body copy (`LabelBody`) uses the emboldened Barlow
  from the theme; don't set thin body text on the dark background.
- **In-race HUD = raised cream panels.** Readouts go on `HudStyle.panel()` panels with
  `HudStyle.style_panel_label` (no outline); text straight over the track uses
  `style_floating_label` (white, INK halo). Menu screens start their `_build()` with
  `HudStyle.add_backdrop(self)`; their titles use `style_title()` (white on a hard INK shadow).
  On touch the race HUD is drawn at `hud.gd` `TOUCH_SCALE` (0.72 since 2026-12-01, the user: "only a bit" bigger; 0.65 from 2026-11-29, 0.8 before;
  the user wanted more of the track in view beside the big pads, then the timer, map and
  speedometer smaller still), no text under `MIN_FONT`; buttons, the mute button and banners use
  `TOUCH_BUTTON_SCALE` (0.82; in portrait the restart, pause and mute buttons are centred on the top bar, `MuteButton.top_y`; the restart chip shows on every device, the pause chip on touch). Place readouts in `_layout_*()` with `_box()` / `_span()` /
  `_font()`, which apply it, never by setting offsets or font sizes directly.
- **Polish stays minimal** (the user, 2026-11-23: "dont go overboard ... keep it minimal in
  taste and smooth and high resolution"): short eased tweens (0.2-0.45 s, back-out for things
  landing), one sound per moment, everything drawn as vectors (`_draw`, SVG on the Reddit
  pages), never pixel art or bitmaps that scale. The ideas the user put off are listed in
  `docs/TODO.md` ("Polish for later"); ask before adding more.
- **Smooth edges by hand.** The Compatibility renderer has no 2D MSAA and `Polygon2D.antialiased`
  does nothing, so pass `antialiased = true` to `Line2D` / `draw_line` / `draw_arc` / `draw_circle`,
  and call `HudStyle.feather(polygon)` on opaque `Polygon2D`s that sit on a contrasting colour.
- **Mind the draw calls (phones).** Rects that share a texture batch into one draw call, but
  every polygon, `draw_circle` and antialiased line is a draw call of its own, and a big
  custom-drawn node submits all its commands every frame, on screen or not. So many small
  static shapes (scenery) are drawn as `HudStyle.draw_disc()` / `draw_disc_line()` discs and
  rects, not circles and lines, and a figure made of many shapes (the car's body, the
  speedometer's dial, the pads, the mini map's road) is one `VectorMesh` (`ui/vector_mesh.gd`:
  fills, strokes, raised keys, feathered edges, one draw call), and per-frame drawing redraws
  only on change. A portrait race is ~75-95 draw calls (~1,640 before 2026-11-25 and ~234
  before 2026-11-30, the user both times: low frame rate on mobile); check
  `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME` after adding anything to the race. Anything
  that waits to appear (the readouts and GO! before GO) waits at `hud.gd` `UNSEEN` alpha, not 0:
  the renderer skips what is fully clear, so a first appearance would compile its shaders and
  rasterise its text on that frame (a freeze at GO until 2026-11-30).
- **Only the car is drawn between physics steps** (2026-11-30, the user: frame drops). Physics
  runs at 60 Hz; on a faster screen the camera (it turns with the car) moved in uneven steps.
  `physics/common/physics_interpolation` is on, the tree's root is switched off
  (`game_data.gd`), and `Car.tscn` switches the car on, so the car and its Camera2D are drawn
  between steps. Everything that moves in `_process` (menus, HUD, tweens, the car's Look, Fx
  and shadow) must stay off (`car.gd` `_unsmoothed()` for children it adds), or it lags a step.
  Teleporting the car mid-race needs `reset_physics_interpolation()`. `tests/smooth_test.gd`
  guards it. **A world-space `CPUParticles2D` (`local_coords` off) is smoothed whatever its own
  mode**: with the project setting on, Godot emits it from a blend of its last two physics-step
  positions. So moving one to a new spot (a spark burst at a new wall hit) needs
  `reset_physics_interpolation()` after it, or it fires at the old spot (2026-12-01, the user:
  sparks "in a different place as well"; `car_fx.gd` `_jump_to()`).
  On Reddit the page caps the device pixel ratio the engine sees at 2 (`game.ts`
  `MAX_PIXEL_RATIO`).
- **Never redraw polygons every frame** (2026-11-26, the user: low frame rate on desktop). Each
  polygon a `_draw()` makes (`draw_colored_polygon`, `draw_circle`, antialiased lines and
  polylines, StyleBoxFlat) is a vertex buffer rebuilt on every `queue_redraw()`, which through
  a browser's WebGL cost a race ~20 ms a frame. Draw a shape once and animate it with its
  node's `position` / `rotation` / `scale` / `self_modulate` (or a shader uniform, like the
  speedometer's arc); per-frame redraws may hold only rects (`draw_rect`,
  `draw_texture_rect`, which batch and build nothing). The car, mini map, speedometer, boost
  pads and speed lines all work this way. To see the browser's cost without a browser, run the
  game natively with `--rendering-driver opengl3_angle` (the same ANGLE/Direct3D path; vsync off
  to read the frame time).
