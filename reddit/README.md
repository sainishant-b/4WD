# fourwd — Daily Circuit

A top-down time-trial racer where you steer the **front and rear wheels separately**. Every day
brings a **brand-new circuit**, never seen before: race it, climb today's board, score points in
the week's championship, and keep your streak going.

## How to play

1. Open today's post and tap **Drive**. The game opens on **Today's Circuit**: a map of the
   track, its medal times and a **DRIVE** button.
2. Race **one lap** through the gates as fast as you can. The gold arrow points to the next gate
   and the mini map shows the whole circuit.
3. **Stay off the walls.** Hits one to four are warnings; the **fifth wall hit ends the race**.
   Gold **boost pads** shoot you down the straights.
4. Finish to see your place on today's board, your streak and when the next circuit starts.
5. Just want to drive? **Casual** (on Today's Circuit or the menu) opens the seven hand-made
   circuits for three laps with no wall-hit limit, at the speed you pick: **EASY**, **MEDIUM**
   or **HARD**. Casual times stay on your device.

### Controls

| | Phone (two thumb pads) | Keyboard |
| --- | --- | --- |
| Front wheels | left pad, press left / right | **A / D** |
| Rear wheels | right pad, press left / right | **← / →** |
| Accelerate | automatic: the car drives itself | automatic |
| Boost (one burst, then it refills) | the BOOST key on top of either pad | **W** or **↑** |
| Restart | the round-arrow button at the top (or RESTART under a stuck car) | **R** |
| Pause | **II** button | **Esc** |
| Hide the controls legend | | **H** |
| Menus, results, pause | tap the buttons | each button's key, shown on its corner: **Enter** drive / next, **R** retry, **M** menu, **Esc** back |

### The trick

- Steer front and rear **opposite ways** and the car spins in a very tight circle (a pivot).
- Steer them **the same way** and it slides sideways (a crab walk).
- Use both to get through hairpins without brakes: the car never stops accelerating, so you
  steer through every corner. Phone and keyboard have exactly the same controls, so the
  leaderboard is fair.

### Daily circuit, boards and streaks

- A **new circuit every day** at **00:00 UTC**, never repeated. The weekday sets how hard it is:
  **Monday is difficulty 1** (a wide, flowing loop), each day after is narrower and faster with
  more hairpins and esses, up to **Sunday's difficulty 7**.
- **Earlier circuits:** on the level screen, the **◀ ▶** arrows (or the Left / Right keys) beside
  the day step back to Daily Circuit #1 and forward to today. Race any of them from the card
  itself: the time counts on that day's board and that week's points, but never your streak.
- **TODAY**: fastest lap on today's circuit.
- **WEEK**: the week's championship, Monday's circuit to Sunday's. Each day's top 10 score
  **25-18-15-12-10-8-6-4-2-1** points; most points wins the week (more wins breaks a tie). It
  starts again every Monday, and today's points can still change until the day ends.
- Every row shows the player's Reddit avatar (or their initial if they have none).
- **Yesterday's podium:** each day's post opens with a pinned comment naming the day before's
  top three (and on a Monday, last week's champions).
- **This week** on the post: a medal or a tick on each day you raced, Monday to Sunday. Tap a
  day you missed to open its post: it still scores WEEK points.
- **Your record** beside it: circuits raced, your medal on each (gold, silver, bronze), days
  won and weeks won.
- Finishing today's circuit on consecutive days builds your **streak**.
- **Streak flair (optional):** after a race, tap **SHOW MY STREAK AS FLAIR** to show
  "🔥 4-day streak" as your flair in this subreddit. Tap again to turn it off; your own flair
  comes back.
- **After a race**, if you like: **SHARE** your time, **COMMENT** it (you see exactly what will be
  posted from your account and can add your own words; nothing posts until you confirm; a plain
  time goes under the day's pinned times thread), or **JOIN** the subreddit. Each does only that.
- You can play logged out. **LOG IN TO RANK** on the results card opens Reddit's log-in, and the
  time you just set counts once you are logged in.
- Older posts stay playable on their own circuit, but only today's counts for streaks.

Times are kept by the app in this subreddit (by Reddit username) and nowhere else. A comment
is only ever posted when you confirm it.

---

## For developers

This folder is the [Devvit Web](https://developers.reddit.com/docs/capabilities/devvit-web/devvit_web_overview)
app. The game is the Godot 4 project in the parent folder; its Web export is copied into
`public/` and booted by a loader that satisfies Reddit's content-security policy.

### How a post works

1. The post renders `public/splash.html` inline: the day, today's circuit (name and a picture,
   from `src/client/tracks.ts`, drawn as the race looks at night with a racer lapping it), the
   steering demo, the viewer's best time, rank and streak, and the week strip (each day of the
   post's week, the viewer's medal on it, a past day opening its post) with their record.
2. **Drive** opens `public/game.html` in expanded mode, which downloads and starts the engine:
   `index.wasm.gz` (about 6 MB instead of 24), unzipped in the browser and kept in the Cache API
   so a returning player downloads nothing (`src/client/engine-files.ts`). The engine and the
   game's `index.pck` are cached apart, but each app version is served from its own web address
   (`…-<version>-webview.devvit.net`) with its own empty cache, so the first open after every
   upload downloads the whole ~7 MB again; later opens of that version are cached. The engine
   is fourwd's own smaller build of Godot's web template (`tools/build-engine.mjs`: no 3D and
   only the engine modules the game uses; 6.1 MB gzipped instead of 9.7).
   While the page is hidden (a phone's home button) its sound is suspended and a race pauses
   (`src/client/background-audio.ts`). On phones and tablets the engine draws at most once per
   9 ms, so a 120 Hz screen gets an even 60 fps (`src/client/frame-cap.ts`), and the export
   patches Godot's audio worklet to ask the main thread for audio in batches, and its sample
   looping so the engine's loops play without a gap (see `tools/export-godot.mjs`).
3. The page exposes `window.FWS` to the game (`src/client/game.ts`): `init` holds the day's data,
   `request(method, path, body, done)` calls the server, and `login()`, `share()` and
   `comment()` open Reddit's log-in, Reddit's share sheet and the page's COMMENT sheet. The game
   reaches it through `JavaScriptBridge.get_interface("FWS")` (`scripts/reddit.gd`), opens on
   Today's Circuit, posts finished races and reads the leaderboards. A run raced logged out is
   kept in `localStorage` and posted after the log-in reloads the page.
4. `devvit.json` also names `game.html` as the `_direct_launch` entry, so Reddit's game lists
   (Daily Games, Featured) open straight into the game.

### Commands

```bash
npm install
npm run build:engine   # once: build the slimmer Godot web engine into engine/ (see tools/build-engine.mjs)
npm run export:godot   # export the Godot project into public/ (+ index.wasm.gz), write src/client/tracks.ts
npm run build          # bundle src/client -> public/, src/server -> dist/server/
npm test               # unit tests: daily rules, streak flair, engine loader
npm run typecheck
npm run local          # local preview with a strict CSP and an in-memory API
npm run dev            # devvit playtest on your test subreddit
npm run upload         # build + devvit upload (private; do not publish during the hackathon)
```

`npm run export:godot` finds a Godot 4 editor in `~/Downloads`; set `GODOT=<path>` to use another.

### Layout

| Path | What it is |
| --- | --- |
| `devvit.json` | App config: post entrypoints, server, permissions, menu item, the hourly daily-post cron |
| `public/` | Uploaded to the web view. Hand-written: `splash.html`, `game.html`, `styles/`, `fonts/`. Generated: `splash.js`, `game.js`, `godot-config.js`, `index.*` |
| `src/client/` | Web view scripts (`splash.ts`, `game.ts`, `engine-files.ts`: gzipped + cached engine download, `frame-tip.ts`: the loading screen's "pick Desktop" tip on a computer); `tracks.ts` is generated by `tools/track-shapes.gd` |
| `src/server/` | `daily.ts` (rules), `flair.ts` (streak flair) and `social.ts` (COMMENT / JOIN), all without Devvit imports; `daily-tracks.ts` (the generated circuits, written by `../tools/daily_tracks.gd`) and `circuit-shape.ts` (their outline for the splash); `index.ts` (Hono routes), tests |
| `src/shared/api.ts` | Request/response types shared by both sides |
| `tools/` | `build-engine.mjs` (the slimmer engine), `export-godot.mjs`, `track-shapes.gd`, `build.mjs`, `serve-local.ts` |
| `engine/` | The built engine (`web_nothreads_release.zip`, git-ignored), the Web preset's release template |

### Server API

| Route | Purpose |
| --- | --- |
| `GET /api/init` | Day, `currentDay` (the newest day, for the card's arrows), today's circuit (its id, and its outline for the splash), your best/rank/streak, top 10, time to the next circuit, the week strip (`week`) and your record (`career`) |
| `POST /api/run` `{ levelId, timeMs }` | Record a finished race on the circuit's own day (its id says which: 1000 + day; any day up to today; the streak only for today's; refused under half the circuit's gold time); returns your place on the day raced, streak, the week's standings, time to the next circuit |
| `GET /api/leaderboard?board=week\|day&limit=<n>&day=<n>` | One board and your row; `day` (1 to today) asks for an earlier day's board and its week |
| `POST /api/flair` `{ on }` | Opt-in streak flair on/off (saves and restores the player's own flair) |
| `GET /api/comment` | The line COMMENT would post (shown before the player confirms) |
| `POST /api/comment` `{ words? }` | Post the player's time as their comment: under the pinned times thread, or top-level with their words |
| `POST /api/join` | Subscribe the player to the subreddit (their tap only) |
| `POST /internal/scheduler/daily-post` | Hourly cron, a minute past (`1 * * * *`): count the day before's winner (once), and if the day's post is not up yet, create it and its pinned times thread (with the day before's podium). The post goes up at 00:01 UTC; a missed run is made up within the hour, and each post made is logged |
| `POST /internal/menu/post-create` | Moderator menu: create (or jump to) today's post |
| `POST /internal/triggers/on-app-install` | Create today's post when the app is installed |
| `POST /internal/triggers/on-app-upgrade` | Create today's post, if it is missing, when a new version is installed (so a deploy also puts a missed day right) |

A post stores its day in `postData`, so older posts stay playable on their own circuit and board.
Only a finish on the current UTC day extends a streak.

### Data

Stored in Devvit redis, per subreddit install: each day's board (the week's championship is
worked out from those when it is read), each player's streak and record (circuits raced,
medals, days and weeks won), and (only for players who turn on streak flair) the flair they
had before, keyed by Reddit username, whether they tapped JOIN, the id of each post's pinned
times thread, and a 30-second marker after a comment. Day boards and streaks expire 90
days after their last write; each player's avatar URL is kept for a day. Nothing is sent off
Reddit.

### Fonts

Chakra Petch and Barlow, SIL Open Font License (`public/fonts/*-OFL.txt`).
