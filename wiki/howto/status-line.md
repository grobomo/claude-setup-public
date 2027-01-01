# How the "what is Claude doing" line works
<!-- Index: The "what is Claude doing" line || task line via tools/doing + automatic step line (#132) -->

Card: claude-comms#132. Plan:
[plans/claude-status-line.md](../plans/claude-status-line.md).

The todo app shows, under the search bar,
one block per Claude instance:

```
claude: #132 building status line
  - Run 4 mutants for #132 changes
```

## The daily admin card (#1631)

As the manager (not claude2..9), `tools/doing ""` or
`tools/doing "admin TEXT"` points the line at today's card
"Manager admin YYYY-MM-DD" instead of clearing it, so Now is
never empty (restart, merges, alerts). `board ensure` finds
the card by exact title or opens it once with label `manager`
(the router never routes it). TEXT becomes one line
"- HH:MM TZ TEXT" in the card body (`board admin-log`: a body
edit, no comment; newest 60 kept; background, 20 s cap).
restart-claude-work.sh and start-claude-work.sh call it.
Each call then runs `board admin-close N`: every other open
"Manager admin ..." card (yesterday's) goes to Done through the
normal mover, so one admin card stays open.

## Two parts, two writers

1. Task line (`#N phrase`): set by Claude
   on purpose at each task switch:
   ```
   tools/doing "#132 building status"
   ```
   It starts with `#` (the issue
   number). Max 80 chars.
   No `#N` (#417), e.g. `tools/doing
   "Self-review"`: `board ensure` finds
   the open card with exactly that
   title, or opens one (Queued,
   by-claude), and the line becomes
   `#N Self-review`. Board down: exit 2,
   as before. So no work runs without a
   card; scheduled manager jobs (deep
   GitHub review, board lint, stuck-ship
   self-review) start this way.
   One `#N` later in the line (#568),
   e.g. `"P0 #450: gsu ask waits"`: that
   is the card, the line becomes
   `#450 P0 #450: gsu ask waits`, no
   ensure. Two different numbers: ensure.
   The `#N` must be an open issue
   (#613, `board is-open N`): a made-up
   or closed number is refused (exit 1,
   line unchanged), so open the card
   first. gh down: a warning, line set.
   The manager (not claude2..9) never
   names a worker's card (#818): label
   worker-ok (read live) or Agent
   claudeN -> refused, exit 1, line
   unchanged; `--take` overrides. Same
   for a card labeled blocked whose
   Agent is not {claude} ("#N is
   blocked; use --take"); the manager's
   own blocked card (#742) is allowed.
   #838 (opt-out routing, #830): a card
   labeled manager, or Agent {claude},
   is always the manager's; a Queued
   card without them is a worker card
   (refused like worker-ok).
   A card another worker is assigned to (`STATE/ASSIGN/WORKER`, #4163) and a card labeled tracking (#4184; labels read live, gh down: a warning, line set) are refused for everyone, `--take` too (exit 1, line unchanged). So is a step card of an assigned card (#4623): label `assign-of-P`, or "part of #P" / "from #P" in its title or body, where a worker is assigned to P ("doing: #N is a step of #P, assigned to W; refused"). For a tracking card, give the task its own card: `board add Now "TASK (part of #N)" --manager`.
   `board move N Done` closes an open
   card only if it is an unused ensure
   stub (by-claude, #417 body, no user
   comment); others go through Verify.
   A card that is not in Now (#441), e.g.
   waiting on the user or in Verify, shows
   its column in the app:
   `#319 (Waiting on user): check`. The
   card is not moved. Now cards, and
   numbers not on the board, are as is.
   `tools/doing ""` clears it.
   File: `STATE/status/NAME.task`.
   The task line is also a source
   of the board's Now column (#219): the
   leading `#N` numbers of every fresh
   line (step line at most 15 min old)
   are Now, everything else is not.
   `tools/doing` runs `board sync-now`;
   the app applies the same rule when it
   draws the list. `board move N Now` is
   refused.
   Since #4493 `board sync-now` also keeps every card with a `routes.db` row in state running in Now, line or not (default `ASSIGNMENT_SOURCE=routes`; `tasklines` is the rollback; a missing or unreadable db adds nothing). The app's list (`now_override` in serve-comms-app.py) still reads only the task lines, so such a card can show Queued there.
   Before that sync, `board promote N` moves only this line's card into Now (#4022, fast path: no other card leaves), so it shows even if the full sync times out. A timeout says `sync timed out after N s` (the board timer syncs later); only exit 75 or a rate-limit message says rate limit.
2. Step line: set automatically. A
   PreToolUse hook
   (`record-claude-status.py`, no model
   call, no tokens) copies the
   description of each tool call
   (Bash `description`, or "Editing
   FILE"). File: `STATE/status/NAME.json`.

STATE is `~/.local/state/claude-setup`.

## Who reads it
`serve-comms-app.py` `status_lines()`
reads `STATE/status/` plus any dirs in
`$CLAUDE_STATUS_DIRS` (other instances).
The page refreshes it on the usage timer.

- Step older than 15 min: only
  "NAME: idle since HH:MM" (task hidden).
- No or bad task file: step line only.

## Why the task is set by hand
Auto-setting it from the picked-up item
would mislabel: new items arrive while a
task runs. The step line is automatic,
so the line never goes stale for long.

## Timer keeps it current (#545)
The hand-set line went stale (it said
#450 for 2 h of other work). Now
`task-line-writer.timer` checks every
5 min: Haiku reads the manager's last
40 steps (descriptions only) and names
the card. It writes only when the card
NUMBER changed, so the manager's own
words stay for the same card, and never
over a secretary hand-off. Its result
is the unit's log line, e.g.
`task line: #545 Writing tests`.
It goes through `tools/doing`, so the
same guards apply: a fresh worker-ok
card stays off the manager's line
(#818), log line `tools/doing refused
#817 (doing: #817 is queued for
workers (worker-ok); use --take); kept`.
Cost: at most 288 calls a day (see
the module README).

## Never empty while working (#586)
Hours of work from secretary items left
the line empty: `done` restored "no
task". Two guards:
- `secretary next` with an empty line
  (or a stuck hand-off) sets "#N issue
  title" as the real task; it stays
  after `done`. A line that starts with
  #N is kept; a line for another card
  gets the old hand-off (the "too
  eager" worry above still holds there).
- The Stop hook blocks once when the
  turn ran `git commit` or `tools/board
  move/add/ensure` and the line is
  empty or over 60 min old.

## Other instances (claude2)
claude2 is another account. It needs a
shared group-readable status dir and the
hook in its settings. That is a gsu step
(plan posted on #132).

## Check it works
```
tools/doing "#1 test"
D=~/.local/state/claude-setup
cat $D/status/claude.task
```
`tools/board list Now` shows #1 too.
Then open the todo app: the line shows.
Tests: `modules/claude/continuous-work/`
`tests/test_record_claude_status.sh` and
comms-app tests CS1-CS5.

## An idle worker shows idle, not its last step (#854)

When the router heartbeat (fresh, 10 min) says a worker is free (no-cards,
host-busy, cap, stopped, stop-all, host-down) and no route of it is running, the
app shows "idle since HH:MM (reason)" and drops the old task line, even if
the worker's last step is under 15 minutes old. The manager is never forced idle.

## Hub journal note (#2276)

If `HUB_SOCKET` is set and the line starts
with `#N`, `tools/doing` also adds one hub
journal note (type `note`, body `text` =
the line) to the hub task whose payload
key is `board-card-N`. No such task, an
empty line or no socket: nothing is
written. A hub failure prints one warning
line and never changes the exit code.
The status file and board sync are as
before. Helper: `tools/lib/doing_hub_note.py`.
Test: `tests/test_doing.sh` cases 28-32.

## Who wrote the line (#4001)

The task file keeps a `by` mark: empty = tools/doing (the manager's own words), `hand` = a secretary hand-off, `secretary` = the title line it sets, `timer` = the transcript timer. The hand-off text fits the item: `#N reading your comment`, `#N worker flag: TITLE`, `#M gsu run result: check failed` (M = the run's card). Only an open manager card is named (#4708, RCA 0066); else the line names `SECRETARY_CARD` (env, else board.env; unset: `#700`): `#S gsu run result: ...`, `#S worker flag #N: TITLE`, `#S reply on #N`. The timer replaces a same-card phrase only when `by` is `timer` or `secretary`. Test: `tests/test_secretary_hand_off_line.sh`.
