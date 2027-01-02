# RCA: Manager forgets a problem once it is delegated (#4748)
<!-- Index: RCA: manager forgets delegated problem || #4748 -->

Correction: 2026-12-31 22:06 CST #4748
Prevents: dl-b19794db dl-8074fbe8 dl-2d1a7849

## Symptom
The user said at 22:04 the session handoff must pick up exactly where the last session stopped, and at 22:06 that the manager forgets a problem once it delegates it and moves to the next item. The correction detector then listed no open case at 22:15 (`user-corrections.py --open` printed `[]`).

## Timeline
- 22:04 CST: user correction about the session handoff.
- 22:06 CST: user correction about forgetting delegated problems.
- 22:15 CST: `--open` printed `[]`: no case was opened for either.

## Cause chain (5 whys)
1. Delegated problems were forgotten: nothing tracked them after the hand-off to a worker.
2. Nothing tracked them: the board shows cards, not "problems I am still watching".
3. The handoff note carried tasks, not the open train of thought.
4. The corrections went unnoticed: the WRONG regex only knew phrases like "you should not" or "why did you".
5. "we need to fix your ..." and "youll forget ..." are corrections in other words, so the RCA gate never held.

## Why tests missed it
test_correction_gate.sh used one stock phrase. No test used real chat lines.

## Why nobody noticed sooner (missing alarm?)
A missed detection looks the same as "no correction". Only the user's later check showed it.

## Fix
user-corrections.py: two new WRONG patterns ("need to fix your", "you will/you'll forget/lose/miss"). tests/test_user_corrections_handoff_lines.sh holds the two verbatim lines plus a neutral line; each pattern was mutated away and the test failed.

## Prevention
Tracking of pending delegated problems and the exact-resume handoff are the planned keys above (dl-b19794db, dl-8074fbe8, dl-2d1a7849). Tests now use verbatim user lines, so a detector gap shows up as a failing test.
