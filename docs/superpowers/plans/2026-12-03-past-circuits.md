# Past circuits inside the post — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Inside a Reddit post, ◀ ▶ arrows on Today's Circuit step to any earlier day's circuit, and a time set there counts on that day's board (never the streak).

**Architecture:** The server takes a run's day from the circuit id the game already sends (1000 + day), takes `&day=` on the boards, and tells the game today's number. The game keeps a "shown day" that it loads into `DAILY_SLOT`; the card, results card and boards read that day instead of the post's.

**Tech Stack:** Godot 4.7 GDScript; Devvit Web server in TypeScript (Hono), `node --test`.

**Spec:** `docs/superpowers/specs/2026-12-03-past-circuits-design.md`

## Global Constraints

- No commit, push, `npm run upload` or `devvit install` unless the user asks.
- Tests must not change the user's `user://save.json` (leaderboard_test puts it back; keep it so).
- Every new button gets a key; the arrows are Left / Right with no key cap (`UiFeel.bind_key(b, [key], [], false)`, like `leaderboard_ui.gd` `_arrow`). SHARE / COMMENT / JOIN / LOG IN / flair stay keyless.
- Colours from `Palette`, buttons by `theme_type_variation`; nothing drawn per frame.
- Never a future day: the newest day shown is today (`currentDay`).
- Godot: `G="/c/Users/saini/Downloads/Godot_v4.7-stable_win64.exe/Godot_v4.7-stable_win64_console.exe"`. Never run Godot tests at the same time as a capture or an export.
- After the work: CHANGELOG, CLAUDE.md, READMEs, `##` doc-comments of touched scripts.

## Review Focus

1. **An older post** (post day 10, today 18): ▶ reaches day 18, its card says TODAY'S CIRCUIT, and a run there extends the streak (it is today's). Test in Task 1 (server) and Task 2 (arrows' range).
2. **Retry after a past race** races the same past circuit and posts its id (the slot is not reloaded to the post's day). Test in Task 3.
3. **A run kept while logged out** posts after the log-in reload: its body carries the circuit id, so the right day is found. Covered by Task 1's id-to-day test; `game.ts` needs no change.
4. **A day the bank lacks** (0, or past the bank) is never shown; the post's own day still works with the hand-made fallback. Test in Task 2.
5. **The leaderboard screen opened from the menu** after stepping the card shows the shown day's boards, titled "DAY n". Test in Task 3.

---

### Task 1: Server takes past days' runs and boards

**Files:**
- Modify: `reddit/src/server/daily.ts` (`submitRun`, `getInit`, new helpers)
- Modify: `reddit/src/server/index.ts` (`/api/leaderboard`)
- Modify: `reddit/src/shared/api.ts` (`InitResponse.currentDay`, `RunRequest` doc)
- Test: `reddit/src/server/daily.test.ts`

**Interfaces:**
- Produces: `runDayOf(postDay: number, levelId: unknown): number` — `levelId - DAILY_ID_BASE` when that is an integer day with `hasDailyTrack`, else `postDay`.
- Produces: `askedDay(postDay: number, asked: unknown, today: number): number` — `asked` parsed as an integer string in 1..today, else `postDay`.
- Produces: `submitRun(store, postDay, username, levelId, timeMs, nowMs)` — same signature; the run's day is `runDayOf(postDay, levelId)`; boards in the answer are that day's (and its week's).
- Produces: `InitResponse.currentDay: number` (= `dayOf(nowMs)`). `GET /api/leaderboard?board=…&limit=…&day=n`.

- [ ] **Step 1: Write the failing tests** in `daily.test.ts`:
  - `'a past circuit raced in a later post goes on its own day, never the streak'`: `dailyRun(store,5,'ana',60_000,noonOf(5))`; then `submitRun(store, 6, 'ana', levelOfDay(3), 50_000, noonOf(6))` → `accepted` true, `me` `{rank:1,name:'ana',timeMs:50_000}`, `streak` `{current:1,best:1}`; `getLeaderboard(store,3,'ana','day').me?.timeMs === 50_000`; `getLeaderboard(store,6,null,'day').players === 0`.
  - `'today’s circuit raced in an older post extends the streak'`: `dailyRun(store,5,'ana',…,noonOf(5))`; `submitRun(store, 2, 'ana', levelOfDay(6), 60_000, noonOf(6)).streak` → `{current:2,best:2}`.
  - `'a future day, day 0 and an id past the bank are refused'`: at `noonOf(6)` in post 6: `levelOfDay(7)`, `DAILY_ID_BASE`, `DAILY_ID_BASE + DAILY_TRACKS.length + 1` → `accepted` false.
  - `'boards can be asked for any day up to today'`: `askedDay(6,'3',6)===3`; `'7'`, `'0'`, `'x'`, `'2.5'`, `undefined`, `'-1'` → 6.
  - `'init tells the game today’s number'`: `(await getInit(store, 2, 'ana', noonOf(6))).currentDay === 6`.
  - In `'logged-out players, impossible times and other circuits are not stored'` change the comment to "another day's circuit counts only up to today" (its `levelOfDay(2)` on day 1 is a future day and stays refused).
- [ ] **Step 2: Run** `cd reddit && npm test` — Expected: the new tests FAIL (`runDayOf`/`askedDay` not exported, `currentDay` undefined).
- [ ] **Step 3: Implement** the helpers and `currentDay` in `daily.ts`; `submitRun` computes `const day = runDayOf(postDay, levelId)` first (the rest unchanged); `index.ts` `/api/leaderboard` passes `askedDay(postDay, c.req.query('day'), dayOf(Date.now()))`. Update `submitRun`'s and `RunRequest`'s doc-comments ("the post's circuit or any earlier day's").
- [ ] **Step 4: Run** `cd reddit && npm test` and `npx tsc --noEmit -p .` — Expected: all PASS, no type errors.

### Task 2: The shown day and the arrows on the card

**Files:**
- Modify: `scripts/reddit.gd` (`current_day`)
- Modify: `scripts/game_data.gd` (`shown_day`, `daily_day()`, `show_day()`, `newest_day()`, `date_label()`, `daily_index()`, `is_unlocked()`)
- Modify: `scripts/level_select.gd` (`_build_daily` head)
- Test: `tests/leaderboard_test.gd` ("level select" section)

**Interfaces:**
- Consumes: `/api/init`'s `currentDay` (Task 1).
- Produces: `Reddit.current_day: int` — `currentDay`, or `day` when `isToday` and the field is missing, else 0.
- Produces: `Game.shown_day: int` (0 = the post's day); `Game.daily_day() -> int` (`shown_day` or `Reddit.day`); `Game.newest_day() -> int` (`maxi(Reddit.current_day, Reddit.day)`); `Game.show_day(day: int) -> bool` (sets `shown_day` when `day == Reddit.day`, or 1 ≤ day ≤ newest_day() and `daily_entry(day)` is not empty; false otherwise, nothing changed); `Game.is_today_shown() -> bool` (`daily_day() == Reddit.current_day`); `Game.date_label(day: int) -> String` ("17 NOV"; day 1 = unix 1794787200, 2026-11-16 UTC).
- `daily_index()`: when `daily_day() != Reddit.day`, `DAILY_SLOT` if `load_daily(daily_day())` else -1; otherwise as now. `is_unlocked(DAILY_SLOT)` is true whenever `Reddit.is_available()`.

- [ ] **Step 1: Write the failing checks** in `leaderboard_test.gd` after the "level select" loop (set `game.shown_day = 0` and `apply_init({... "day": 3, "levelId": game.DAILY_ID_BASE + 3, "currentDay": 3})` first, restore day 2 after):
  - `show_day(0)`, `show_day(4)` false; `show_day(1)` true → `daily_index() == DAILY_SLOT`, `level_id(DAILY_SLOT) == 1001`, `is_unlocked(DAILY_SLOT)`.
  - On `LevelSelect` (1280x720 and 390x760): labels contain "TODAY'S CIRCUIT" and a tag "DAY 3 · 18 NOV" on day 3; pressing Left (an `InputEventKey` through `Input.parse_input_event`, as keys_test's `_key`) → labels contain "PAST CIRCUIT", "DAY 2 · 17 NOV", "CIRCUIT #2"; Right twice → back to day 3, the ▶ button disabled; buttons are now DRIVE, Back, How to Play, Casual + two arrows (update the existing `texts.size() == 4` check to count the arrows apart).
  - An older post: `apply_init({"day": 2, "levelId": 1002, "isToday": false, "currentDay": 5})` → `newest_day() == 5`, `show_day(5)` true, `is_today_shown()`.
- [ ] **Step 2: Run** `timeout 120 "$G" --headless --fixed-fps 60 --path . -s tests/leaderboard_test.gd` — Expected: the new checks FAIL.
- [ ] **Step 3: Implement.** In `_build_daily` the DAY tag becomes `"DAY %d · %s" % [d, Game.date_label(d)]` between ◀ and ▶ in an `HBoxContainer` (on a phone that row sits above the title; on a desktop it follows the title). The arrows copy `leaderboard_ui.gd` `_arrow`: `ButtonGhost`, 52x46, `HudStyle.ICON_BACK` / `ICON_NEXT`, disabled at day 1 / `newest_day()`; a press calls `Game.show_day(d ∓ 1)` then `_rebuild()`. Title: TODAY'S CIRCUIT when `Game.is_today_shown()`, else PAST CIRCUIT. Update the `##` header (keys: Left / Right step the day).
- [ ] **Step 4: Run** the same command — Expected: `ALL PASSED` (or the script's pass line), exit 0. Also run `tests/keys_test.gd` (it walks every screen's keys).

### Task 3: Results card and boards follow the raced day

**Files:**
- Modify: `scripts/leaderboard.gd` (`submit_score` / `_on_reddit_run`, `fetch_top`)
- Modify: `scripts/hud.gd` (`share_text`, `_on_share_pressed`, `_show_plate`, COMMENT visibility)
- Modify: `scripts/leaderboard_ui.gd` (`_board_title`, the DAY status line)
- Test: `tests/leaderboard_test.gd`

**Interfaces:**
- Consumes: `Game.daily_day()`, `Game.is_today_shown()` (Task 2).
- `fetch_top`: appends `&day=%d` only when `Game.daily_day() != Reddit.day` (existing paths stay byte-identical).
- `_on_reddit_run`: `prev_rank` is `Reddit.day_rank` and `Reddit.day_rank` is updated only when the run's level id is `Reddit.daily_level_id`; otherwise `prev_rank` 0.
- `hud.gd`: circuit number = `Game.daily_day()`; "today" wording when `Game.is_today_shown()`, else "ON DAY n" / "DAY n RANK" (as the old-post wording now); share drops ", … today" → ", #r of n" ; `_comment_btn` visible only when `Game.daily_day() == Reddit.day` (plus the present rule).
- `leaderboard_ui.gd` `_board_title`: DAY board is "TODAY" when `Game.is_today_shown()`, else "DAY %d" % `Game.daily_day()`; the status line's "today"/"that day" reads the same.

- [ ] **Step 1: Write the failing checks** in `leaderboard_test.gd` after the existing results-card section (post day 2 `currentDay` 2, `game.show_day(1)`, the stand-in `/api/run` answering as for any id):
  - a finish on `DAILY_SLOT` posts `{"levelId": 1001, …}`; a retry (`race._finish()` again after `change_scene_to_file(Main)`) posts 1001 again.
  - the plate caption is "TOP 10 ON DAY 1" (rank 3) and the roll starts from the field size, not `Reddit.day_rank`; `hud._comment_btn.visible == false`; `hud.share_text()` contains "Daily Circuit #1" and not "today".
  - `board.fetch_top(board.DAY)` calls `/api/leaderboard?board=day&limit=25&day=1`; the Leaderboard screen's `_board_title(1) == "DAY 1"`.
  - `game.shown_day = 0` afterwards; the existing day-2 checks still pass unchanged.
- [ ] **Step 2: Run** the leaderboard_test command — Expected: the new checks FAIL.
- [ ] **Step 3: Implement** per the Interfaces above; update the `##` headers of `leaderboard.gd`, `leaderboard_ui.gd` and the results-card comments in `hud.gd`.
- [ ] **Step 4: Run** leaderboard_test, keys_test, rules_test, touch_test — Expected: each exits 0 with its pass line.

### Task 4: Screenshots, docs and an independent check

**Files:**
- Modify: `tests/capture_screens.gd` (one past-circuit card shot next to the existing Today's Circuit shot, phone + desktop)
- Modify: `docs/CHANGELOG.md`, `CLAUDE.md` (the "Reddit = a new circuit every day" paragraph: past days from the card, "the server takes a run only on the post's day's circuit" becomes "on any day up to today, by the circuit's id"), `reddit/README.md`, `README.md` if it describes the Reddit flow, `docs/DEVPOST.md` if it lists features, `docs/TODO.md` tick.

- [ ] **Step 1:** Add the shot; run `tests/run_offscreen.ps1` in the background (never on the user's desktop); look at the new PNGs (arrows fit beside the tag on 390 px; nothing under the mute button's corner).
- [ ] **Step 2:** Write the docs.
- [ ] **Step 3:** A separate agent (not the author) checks the card, results card and board against the rest of the screens (ui-consistency verifying) and reviews the whole diff; fix what it finds; re-run Task 1–3's test commands.
