# To do: Reddit Game of the Day hackathon

Deadline: **Tue 8 Dec 2026, 6:00 pm Pacific = Wed 9 Dec, 7:30 am IST.** Judging runs 9–16 Dec.
Judged equally on **Delightful UX, Polish, Reddit-y, Daily Content**. Submit as a **port**
(the earlier browser version) to compete for **Best Ported Daily Game** as well.

Tick items off here as they land; the CHANGELOG has the details.

## 1. Get it running on Reddit (blocker, do first)

- [x] `cd reddit`, `npx devvit login`, then `npm run dev` (playtest). It runs on Reddit (2026-11-20).
- [x] Open that post on a phone in the Reddit app: the user played it on a phone and it runs
      (2026-11-30); the BOOST key's look was the one fix.
- [x] Check the `.wasm` is accepted: the playtest runs the engine on Reddit (2026-11-20).
      Re-check after `npm run upload` in case review treats it differently.
- [ ] Check logged-out play (it should still run, just not rank).
- [x] Register the app as **`fourwd`** (`npx devvit init --force` in `reddit/`), then playtest.
- [x] First playtest fixes (2026-11-20): less drift, Today's Circuit screen (one map + diagram),
      picture-only How to Play, thumb pads in the browser's mobile view.
- [ ] Re-test on Reddit after `npm run export:godot`: does the car feel planted enough now?

## 2. Daily content

- [x] **Daily maps** (2026-11-20, the user's direction): seven maps, one per weekday, Monday the
      easiest; every map ~50% longer with new corners; ranked races are one lap; a casual mode
      plays any map for three laps with no wall-hit limit.
- [x] **A new circuit every day** (2026-11-27, the user: "no repeats", seven difficulty levels in
      increasing order through the week): `tools/daily_tracks.gd` generated 735 days (to Nov
      2028), each checked and lapped by a bot; WEEK championship (F1 points from each day's top
      10) replaced OVERALL and the level boards on Reddit.
- [ ] Before Nov 2028: run the generator again for more days (README, "The daily circuits").
- [x] Harder Mondays: a sweep and a shallow hairpin, every Monday made again (2026-11-30).
- [x] Splash picture of the day's circuit drawn from the game's eased centre line, no spikes (2026-11-30).
- [x] Casual car speed EASY / MEDIUM / HARD (2026-11-27, casual only, no board).
- [ ] The user tries the casual speeds, then decides whether speed classes come to ranked (own
      TODAY / WEEK boards per speed; no points multiplier) or stay casual-only.
- [ ] Medal times calibrated from real laps on every level (one-lap targets come from a bot).

## 3. UX and polish

- [x] One tap from the post to the race: on Reddit the game opens on Today's Circuit (DRIVE
      is one tap); How to Play sits behind its "?" button.
- [x] How to Play as step-through cards with moving car demos, TIPS (front + rear = tighter
      turn; turning slows you) and RULES; compulsory before a player's first race, Reddit too
      (2026-11-29, the user asked). SKIP ALL, and never forced once a map is finished
      (2026-12-01).
- [x] Bare start (timer, mini map, start lights only); no best-time panel or moves hint in a
      race; smaller timer, mini map and speedometer on phones (2026-11-29).
- [x] A key for every button on a keyboard, shown as a key cap on its corner (2026-11-29).
- [x] Faster start: engine and game cached apart (an update re-downloads ~1 MB, not 10),
      no race preload on Today's Circuit, ~10x faster bend easing (2026-11-30).
- [x] Start screen (the post's splash): today's level name and a picture of the track (from
      the game's own shapes, `src/client/tracks.ts`). Fits a 512 px post.
- [x] Attribution on the splash: "by u/donomadoit" under the title.
- [x] Result card on Reddit: place on today's board ("#12 of 340"), streak, countdown to the
      next circuit, one clear next step (Leaderboard -> the new TODAY board). 2026-11-20.
- [x] Wording pass on How to Play: now pictures and key caps, no sentences.
- [x] Loading time: the engine downloads gzipped (38 MB -> 9.7 MB) and is cached for return
      visits (`reddit/src/client/engine-files.ts`). 2026-11-20.
- [ ] If phones are still slow: a custom Godot web template (3D and unused modules off) could
      roughly halve the engine. Needs emsdk + scons and a source build.

## 4. Reddit-y features

- [ ] **Blocked:** Devvit Journeys events. The protocol exists, but no SDK release (0.15.3,
      0.15.4) exposes it to apps yet, and it refuses playtest versions and apps Reddit has not
      allowlisted. Revisit if a newer `@devvit/web` adds it.
- [x] Results card next steps (2026-11-25): SHARE, COMMENT (the player's time, with their own
      words if they want, from their account; plain times go under the pinned times thread),
      JOIN r/<sub>, and LOG IN TO RANK when logged out (the run counts after the log-in).
- [ ] Check them on real Reddit: COMMENT and JOIN post from the app account (with "— u/name")
      until the app is approved; the share sheet and log-in prompt open; the times thread is
      pinned on the day's post (the app account must be able to distinguish comments).
- [ ] Check direct launch from a Daily Games / Featured surface opens the game (once listed).
- [x] Yesterday's podium in the pinned times thread (and last week's champions on Mondays);
      the week strip on the post (a past day opens its post); each player's record (circuits,
      medals, days and weeks won); medals in SHARE and COMMENT (2026-11-30).
- [x] Server refuses times under half the day's gold (2026-11-30).
- [x] Streak flair, opt-in from the results card ("🔥 4-day streak"); the player's own flair
      comes back when they turn it off. 2026-11-20.
- [ ] Check streak flair on real Reddit: the subreddit may need user flair enabled
      (mod tools > User flair), and the app account must be allowed to set it.
- [x] Reddit avatars on the leaderboard (2026-11-20): snoovatars on every row, initials for
      players without one.
- [ ] Check avatars on real Reddit: if the web view refuses `i.redd.it`, rows show initials.
      Then the server would have to fetch the pictures (`permissions.http.domains`, reviewed).

## 5. Submission (Devpost + Reddit)

- [x] **Player-facing `README.md` in `reddit/`** (the app root): what the game is, how to
      play, controls, daily rules, boards; developer notes below. 2026-11-20.
- [ ] `npx devvit upload` (stays private), then note the app link
      `developers.reddit.com/apps/<app-name>`.
- [ ] A **public** subreddit with fewer than 200 members, the app installed
      (`npx devvit install r/<sub>`), and a public demo post. If the subreddit stays private,
      install `developers.reddit.com/apps/devvit-dev-bot` so admins can join (the rules name
      it; we had `dr-admin-approve` here until 2026-11-25).
- [ ] Devpost text: **drafted in `docs/DEVPOST.md`** (features, how to play, how it was
      built, what changed since 11 Nov, port note). Fill in the links, "What I learned", and the
      checks at the bottom, then paste it into Devpost.
- [ ] Demo video under 1 minute (optional but recommended), uploaded publicly to YouTube.
- [ ] Repo link: https://github.com/sainishant-b/4WD (optional field).
- [ ] Developer feedback survey (optional, separate $200 prize).
- [ ] Do **not** `devvit publish` before the hackathon ends; Reddit asked for private uploads.

## Done recently

- [x] Seven levels (one per weekday) with difficulty rising from Level 3; hairpins and
      switchbacks on Levels 4–7.
- [x] Wall hits = game over (three at first; five since 2026-11-21).
- [x] Boost pads, a night-circuit look, a new car, sparks, crash bursts, trails, speed lines and
      sounds; cars 20% slower, roads 30% wider (2026-11-22). Stunt ramps tried and removed
      (2026-11-23), gate numbers removed, menu stripes drift.
- [x] Steering fix: no spinning on after letting go, turns no longer add speed, wheels centre
      faster (2026-11-23). Medals re-set from the bot; Reddit boards on the `grip:` tag.
- [ ] Feel the pads, the slower cars and the new steering on a real phone; retune medals after
      real laps.
- [x] Polish pass (2026-11-23): loading-bar tyre, screen transitions, splash car, start lights,
      wall-hit pip pop + phone buzz, NEW BEST sticker, rank plate roll, streak flame, leaderboard
      row reveal, button press + click, interface sounds.

## Polish for later (the user's list, 2026-11-23: "keep the rest in a list for future")

- [ ] **Finish-line moment:** a short slow motion and a camera push-in as you cross the line,
      with chequered confetti.
- [ ] **Phone buzz on more moments:** a boost pad and a medal (wall hits buzz already).
- [ ] **Results card build-up:** the card slides up, the medal disc drops in and spins, the
      times count up like rolling digits.
- [ ] **Unlock moment:** when a new level opens, its padlock pops off and the card shines.
- [ ] **Ghost car:** a see-through copy of your best lap races beside you (the biggest one;
      the user left it out of the 2026-11-30 round).
- [x] Phone layout, twin thumb pads, key-cap control hints, mute button on every screen.
- [x] Reddit server: daily board, streaks; per-level boards and OVERALL (sum of best times)
      until 2026-11-27, when the WEEK championship replaced them.
- [x] Handling: grip up and a traction pull, so the car stops drifting into walls.
