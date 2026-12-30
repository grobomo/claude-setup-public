# RCA: user delegate keys claimed 2-3 times with no card (#4293)
<!-- Index: RCA: user keys over-claimed with no card || fixed in #4293, part of #1728 -->

Found: 2026-12-30, planner draft dl-783f3a5b. Part of #1728.

## Symptom
15 user-priority keys have kind "user-overclaimed" rows in the retired file (dl-04465fae, dl-0e83d4e6, dl-299b03da, dl-62d53d29, dl-6910d043 and 10 more), each claimed past the limit of 2 with no card.

## 5 whys
1. Why claimed again and again? Since #4174 (RCA 0069) a user key is never retired, so pick offered it after every claim past the limit.
2. Why no card? A claim goes to a standby worker that can end the run with no post (limit, split run, stop); the claim counts, nothing follows.
3. Why was it not noticed? The only escalation was a row in a file read by the RETIRED-KEY alarm; the key itself stayed in supply, so the next worker took it and the row count grew. A row is not an action.
4. Why did the fix of 0069 allow it? It solved "user keys must not vanish" by keeping them in supply, but gave no step that ends the loop.
5. Why no test? The test only checked that the user key is offered and a row exists.

Not provable here: why each worker ended with no post (planner state is not readable by a worker). The loop is the cause that code can end.

## Options
Reddit: not asked (internal state). A: keep re-offering (status quo, silent). B: retire user keys again (0069 loss). C: after the limit, hold the key out of supply and write one "user-flag" row, so the alarm names it and it needs a card (chosen). D: auto-file a card from the picker (board write under a lock; too big for one change).

## Fix
- p0_step.py: a user key at the claim limit is not offered; one "user-flag" row is written (deduped by key and kind) and a stderr line printed. `free` stays read-only.
- It rejoins supply when a card, commit or post names it, or after `reset`.
- Test: tests/runner/test_p0_step_user_key_flag.py; the mutant that skips the hold fails it.
