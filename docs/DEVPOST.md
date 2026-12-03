# Devpost submission draft: fourwd

A draft to paste into Devpost and edit. Lines in *[brackets]* need filling in or checking before
you submit (links, things not yet verified on a phone).

---

## Project name

fourwd: Daily Circuit

## Elevator pitch (one line)

A top-down racer where you steer the front and rear wheels separately: pivot through hairpins,
crab sideways past walls, and chase today's fastest time on Reddit.

## Category

Game of the Day. Also entering **Best Ported Daily Game**: this is a port of my earlier
browser game.

## About the project

### What it does

Every day a brand-new circuit appears in a Reddit post. You open the post, see today's track
and your standing, tap **Drive** and race one flat-out lap. The twist is the car: the **front and rear
axles steer independently**. Turn them opposite ways and the car pivots on the spot; turn them
the same way and it slides sideways like a crab. Hairpins that would stop a normal car become a
puzzle of when to pivot and when to crab.

- **Daily content:** a **new circuit every day, never repeated**, generated ahead of time for
  two years (735 days). The weekday sets the difficulty: Monday is a wide, flowing loop, and each
  day after is narrower and faster with more hairpins and esses, up to Sunday's. Every circuit
  passed the track checks and was lapped cleanly by a bot driver, whose time sets its medals. A
  new post at 00:00 UTC is created by the app's own scheduler, and older posts stay playable on
  their own day.
- **Casual mode:** seven hand-made circuits, three laps, no wall-hit limit, just the time, at
  the car speed you pick (Easy, Medium or Hard), for players who want to practise without
  pressure or push themselves faster.
- **A daily podium:** each new circuit's post opens with a pinned comment naming yesterday's
  top three, and on Mondays last week's champions.
- **The week on the post:** the post shows Monday to Sunday with your medal on each circuit
  you raced; tap a day you missed to open its post and still score points for the week. Beside
  it, your record: circuits raced, gold, silver and bronze medals, days and weeks won.
- **Earlier circuits inside the post:** arrows on the Today's Circuit card step back to any
  earlier day and race it there, no post-hopping. The time counts on that day's board and
  week, never the streak.
- **Fair boards:** the server refuses any time under half the circuit's gold.
- **Reddit-native competition:** players are their Reddit accounts. After a finish the results
  card shows your place on today's board ("#12 of 340 today", rolling down to it), a NEW BEST
  sticker, your streak and a countdown to the next circuit. The leaderboard has TODAY and WEEK: a weekly championship
  where each day's top 10 score F1 points (25-18-15 ... 1) and the week runs from Monday's easy
  circuit to Sunday's hard one, each row with the player's Reddit avatar. Players can opt in to show
  their streak as their user flair in the subreddit ("🔥 4-day streak").
- **Next steps on Reddit, each one tap:** SHARE your time, COMMENT it from your account (with
  your own words if you like; plain times go under the day's pinned times thread), JOIN the
  subreddit, or LOG IN TO RANK when logged out (the run you just did counts after you log in).
- **Five strikes:** the fifth wall hit ends the race, so every corner matters.
- **Learn it in seven taps (or skip):** before your first race, How to Play steps through one card per
  control, each with a little car doing the move, then two tips (front + rear for a tighter
  turn; turning costs speed) and the rules.
- **Small, smooth touches:** start lights, a striped curtain between screens, a tyre rolling
  along the loading bar, a racer lapping today's track on the post, buttons that press and
  click softly, and a phone buzz on a crash and a boost (Settings can turn it off).
- **Your way round:** Settings can swap the front and rear steering, keys and thumb pads
  alike.
- **Boost pads:** gold chevron pads fling you down the straights.
- **A night circuit:** dark asphalt under street lamps, glowing limit lines, a grandstand and a
  lit gantry at the start; sparks off the walls, light trails, speed lines and a sound for each.
- **Made for phones:** a portrait layout and two thumb pads (left pad = front wheels, right pad
  = rear wheels, three big keys each, BOOST across the top). The car drives itself, so a phone
  and a keyboard have exactly the same controls and the leaderboard is fair. Keyboard on
  desktop.
- **Instant post:** the post itself is a tiny HTML page (today's track drawn as a picture, your
  best, rank and streak); the game engine only downloads when you tap Drive.

### How to play

1. Tap **Drive** on today's post, then **DRIVE** on Today's Circuit.
2. Race one lap through the gates; the gold arrow points to the next one.
3. Steer front and rear opposite ways to pivot, the same way to slide sideways.
4. Hit the boost pads and don't hit the walls five times. Finish to see your
   place today and your streak.

### How I built it

- **Game:** Godot 4 (GL Compatibility renderer), all UI built in code on a small design system.
  The handling is a slip-angle bicycle model with two steered axles, ported from my earlier
  JavaScript version, plus a traction assist so the car goes where its wheels point.
- **Tracks:** each circuit is a list of waypoints turned into a road by a centripetal
  Catmull-Rom spline that is resampled and relaxed so the road edge can never fold over itself.
- **Reddit:** a Devvit Web app. The Godot Web export runs in the expanded post view, on my own
  build of Godot's web engine (no 3D, only the modules the game uses: a third smaller). Reddit's
  content-security policy blocks the inline script in Godot's default page, so the app ships its
  own loader and talks to the game through `JavaScriptBridge.get_interface` (never `eval`).
  A Hono server on Devvit keeps the boards and streaks in Devvit redis.
- **Testing:** headless Godot tests for the track geometry, the five-strike rule, the
  multi-touch thumb pads and the Reddit leaderboard path; unit tests for the server's daily
  rules; a lap bot used to tune the handling (wall hits fell from 26 to 9 across the five
  circuits after the grip change).

### Challenges

- Running a WebAssembly game engine inside a Reddit post under a strict CSP. Godot's own web
  engine is 38 MB; I build it from source without 3D and the modules the game never uses
  (24 MB), ship it gzipped (about 6 MB, unzipped in the browser as it arrives) and cache it, so
  a player coming back for tomorrow's circuit downloads nothing.
- Two-thumb controls for two steering axles: Godot's own controls follow one pointer, so the
  pads read raw multi-touch events.
- Making hairpins drivable: the track builder had to guarantee the road never folds.

### What I learned

- **A browser is its own platform.** The game ran smoothly natively and struggled in a
  browser. Through WebGL every polygon is a separate draw call, and every redrawn shape rebuilds
  its vertex buffer. A race took 28 ms a frame in Edge until I merged shapes into single meshes
  and stopped redrawing them. On phones, a 120 Hz screen asked for twice the frames. Godot's
  audio mixer in a build without threads also woke the main thread 375 times a second, only to
  mix silence.
- **Physics rate is not screen rate.** Physics runs at 60 Hz and the camera turns with the car,
  so on a 144 Hz monitor the world moved in uneven steps. Interpolating only the car and its
  camera fixed it without touching the physics, so times stay comparable.
- **Reddit's sandbox shapes the design.** Its content-security policy blocks Godot's stock
  loader, so I wrote my own. I talk to the game through a JavaScript interface instead of
  `eval`. Every upload of the app gets a new web address, so its first open downloads
  everything again; a slimmer engine build (no 3D, only the modules the game uses, the same
  drawing code) took the gzipped download from about 10 MB to 6 and the first open on a slow
  phone from about 16 s to 13. Tomorrow's circuit on the same version costs nothing to load.
- **A daily game needs a content pipeline.** One hand-made track a day doesn't scale, so the
  circuits are generated:
  - a seeded loop drawn along a spline that can't fold over itself;
  - the same geometry checks as my hand-made tracks;
  - a bot that must lap it cleanly before it's kept.

  The bot's lap sets the medals and the weekday sets the difficulty.
- **Fair beats clever.** Steering two axles while also working throttle and brake was too much
  for two thumbs. So the car drives itself on every device, and phone and keyboard players have
  exactly the same controls. With a shared leaderboard, that matters more than any extra
  control.
- **Community features need consent.** Reddit's rules on acting as the player pushed me toward
  small, explicit choices: you see a comment before it posts, and your flair changes only if you
  turn it on.

### What's next

*[your words; ideas: a ghost car of your best lap (or of today's leader) to race against,
community-made circuits]*

## What changed since 11 Nov 2026 (the project existed before the hackathon)

Before the hackathon this was a desktop Godot game ported from my browser prototype, with
levels, medals, an Appwrite leaderboard and a hidden multiplayer mode. New for the hackathon:

- **Reddit integration (Devvit Web):** the post splash, the CSP-safe engine loader, the game ↔
  server bridge, the daily post scheduler and menu action, and the server's boards and streaks.
- **A new circuit a day:** a track generator (`tools/daily_tracks.gd`) that made two years of
  daily circuits in seven difficulty tiers, each checked by the track tests and lapped by a bot;
  Today's Circuit screen with a map of the track; TODAY and WEEK boards; and the results card
  with place, streak and countdown.
- **Phones:** portrait layouts for every screen and the twin thumb-pad controls.
- **Tracks:** a new track builder (smooth edges that cannot fold), seven circuits (five
  redesigned and grown by half, two new) with rising difficulty and hairpins, one per weekday,
  and the obstacle levels removed.
- **Rules:** ranked races are one lap and five wall hits end them; casual races are three laps
  with no limit.
- **Look and feel:** a saturated "Cobalt & Sun" look (striped cobalt, cream cards with ink
  outlines and hard shadows, red-and-white kerbs), a mini map, a radial speedometer, key-cap control hints,
  step-through How to Play cards, a mute button on every screen, shaded menus, and more grip so the
  car stops drifting into walls.

## Built with

Godot 4, GDScript, Devvit Web, TypeScript, Hono, Devvit redis, esbuild

## Links

- App: https://developers.reddit.com/apps/fourwd
- Demo post: *[link to the post in your public test subreddit]*
- Code: https://github.com/sainishant-b/4WD
- Video: *[YouTube link, under 1 minute]*

## Before submitting, check

- *[Played on a phone in the Reddit app: the engine loads and the pads work.]*
- *[Logged-out play works.]*
- *[The subreddit is public with fewer than 200 members, or devvit-dev-bot is installed.]*
- *[Not published with `devvit publish`.]*
