# 0022: manager task line named a card not in Now
<!-- Index: RCA 0022: manager task line named a card not in Now -->

Found: 2026-12-15 CST, by the user, issue #621 (app side)
and #626 (manager side). Fix: PR for #626.

## Symptom
The manager's task line named a card that was not in the
Now column: once "#394", a PR / Verify card. The app then
showed the manager working on nothing in Now.

## Timeline
- 12-15: #545 adds the transcript writer (Haiku, 5 min).
- 12-15: #613 makes tools/doing refuse closed numbers;
  the writer did not use tools/doing, so it never got it.
- 12-15: #621 reports the drift; #626 fixes the paths.

## Cause chain (5 whys)
1. Why off-Now? Four writers of "my card" never agreed
   with the board's Now column:
   R1 the writer called set_task directly: no open-issue
   check, no sync-now; it picked "#394".
   R2 the PreToolUse gate (#571) checked only that a line
   exists, not that its card is in Now.
   R3 after 15 min idle sync-now moved the card out of Now;
   on resume nothing re-ran sync-now until a tools/doing.
   R4 `board verify/move` of my own card left the line on
   a card that had just left Now.
2. Why four paths? Each feature (#545, #571, #219) added
   its own writer or reader of the task line; tools/doing
   was the one place with all the checks, but only by
   convention, not enforced.

## Why tests missed it
Each test checked its own tool alone (writer: line set;
gate: line exists). No test checked the joint rule "task
line card is in Now".

## Why nobody noticed sooner
Nothing compares the task line with the board; only the
user, looking at the app.

## Fix
- R1: writer -> snapshot check + tools/doing.
- R2: gate denies when the card is known not to be in Now
  or Queued (fails open on a missing or 20 min old
  snapshot).
- R3: writer runs `board sync-now` when the line's card
  sits in Queued.
- R4: `board move`/`verify` of my own card clears my line.
Pinned by modules/claude/continuous-work/tests/
test_task_line_now_626.sh (one section per path).

## Prevention
- The gate is the alarm: any future path that leaves the
  line off Now is denied at the next tool call.
- Lesson: [626-one-writer-per-state](../lessons/626-one-writer-per-state.md).
- Lesson: [626-column-check-not-owner-check](../lessons/626-column-check-not-owner-check.md).

## Follow-up: a Now card another agent holds (#626)
The manager line named #665, a Now card that a worker's task
line owned, so the app found no Manager Now card. The column
check ignored who holds the card. Fix: `owner(n)` (record-claude-status.py,
`--owner N`) = the other agent whose fresh task line leads
with #n. The writer and tools/doing refuse it (`--take`
overrides in tools/doing), and the gate denies it. A worker's
own line still passes. Pinned by section R5 of the same test.
