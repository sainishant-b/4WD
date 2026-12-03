# Past circuits inside the post — design

2026-12-03. The user: "i want the user to be able to play the previous maps inside the game
itself instead of going to a different post".

## Intent

Today a Reddit player can race only the post's own circuit; an earlier day means finding
that day's post (the splash's week strip links to it). The user wants every earlier circuit
playable from inside the game, so a player stays in one post.

## Decided by the user

- **A past circuit's time counts** on that day's leaderboard, exactly as it would in that
  day's own post: that day's board and the week's points, never the streak.
- **Arrows on the card**: Today's Circuit gets ◀ ▶ beside its DAY tag; each tap shows the day
  before / after on the same card (track, difficulty, your best, medal times, DRIVE).

## Approaches considered

1. **Arrows on the card** (picked): least new screen, fits a phone as it is; far-back days
   are one tap each.
2. **A week strip under the card** (seven day chips with medals, ◀ ▶ for weeks): shows at a
   glance which days are raced, but more to build and the phone card is nearly full.
3. **A separate Past Circuits screen** (a grid of day cards): an overview of many days, but
   another screen and button. Dropped for the same reasons as 2.

## Design

**What a player sees**
- The card opens on the post's day, as now. ◀ steps back a day (down to Circuit #1), ▶
  forward (up to today; never a future day). On today's card ▶ is disabled; on #1 ◀ is.
- Title: TODAY'S CIRCUIT when the shown day is today, else PAST CIRCUIT. The DAY tag shows
  the number and date ("DAY 17 · 2 DEC").
- Keys: Left / Right press the arrows (no key cap, like the leaderboard's < >).
- After a past circuit's race the results card says "DAY n RANK" (not TODAY'S), the share
  text names that circuit and drops "today", and COMMENT is hidden (it posts into the post's
  own times thread, which is about the post's day). The streak never moves.
- The leaderboard screen shows the boards of the circuit on the card: TODAY becomes "DAY n"
  for a past day, and WEEK is that day's week.

**Server (`reddit/src/server`)**
- `/api/run`: the run's day comes from the circuit id the game already sends (1000 + day for
  a generated circuit); any day from 1 to today is taken. A hand-made fallback level (past the
  bank, Nov 2028) still means the post's day. Streak only when the day is today (unchanged).
- `/api/leaderboard`: optional `&day=n` (1..today), else the post's day, for both boards.
- `/api/init`: adds `currentDay` (today's number), so the arrows know where today is in an
  older post.
- Late runs on an old day change that day's board after its win was tallied: the same as
  racing in the old post today, so left as it is.

**Game**
- `Game` keeps the shown day (starts at the post's day each load) and loads it into
  `DAILY_SLOT` (`load_daily`); `daily_index()` returns the shown day's slot. On Reddit
  `DAILY_SLOT` is always unlocked.
- `hud.gd` results card, share text and rank roll read the raced day, not `Reddit.day`
  (`prev_rank` only for the post's own day).
- `leaderboard.gd` sends `&day=` for the shown day; `leaderboard_ui.gd` labels the tab.
- A run finished logged out is kept and posted after the log-in reload as now: its body
  carries the circuit id, so the server finds the day.

**Not changed**: the splash's week strip (still opens past posts), casual mode, the
desktop/Android level grid.

## Tests and docs

- `daily.test.ts`: a past day's run in today's post lands on that day's board without the
  streak; a future day and an unknown id are refused; `&day=` boards.
- `leaderboard_test.gd` (stand-in server): a past circuit posts its own id, shows DAY n RANK
  and no COMMENT. `keys_test.gd`: Left / Right step the card. New screenshots of a past card.
- CHANGELOG, CLAUDE.md (Reddit's one-circuit rule), READMEs, doc-comments.

## Left to the builder

Exact arrow look and placement on phone and desktop, the date format, wording of a refused
run, and test details.
