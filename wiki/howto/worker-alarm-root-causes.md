# Why alarms, idle workers and no-card workers keep happening
<!-- Index: Worker alarm root causes: findings (#1671, part of #1420) || read before touching an alarm -->

Findings for #1420 (steps 2-4). Sources: git log, the lessons and RCA named below, and ADR 0124. Commit ids are short hashes (`git show HASH`). Card numbers are bare #N.

## How it works
- Worker states: the read-only view `tools/assignment` (commit 083c9229, #1556) gives each worker one of working, waiting-review, waiting-ci, no-startable-card, paused, error, stopped, orphan, unknown (`STATES` in tools/assignment.py). A remote host that cannot be reached is `unknown`, never `stopped`.
- One source of truth: `routes.db`, written by the router. ADR 0124 (commit 0709c4cc, #1422) makes it the only truth for worker -> card. Status: accepted 2026-12-26 (#3402); ADR line 6: "Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, tools/assignment.py:19); was proposed." The switch is behind `ASSIGNMENT_SOURCE=tasklines|routes`, default routes since #4493 (tools/board:444); `ASSIGNMENT_SOURCE=tasklines` in a unit is the rollback. Running rows keep a card in Now.
- Alarms on real faults only (ADR 0124 "Choice"): error, hung, router dead, unreviewed PR over a limit, merge-queue head stalled, a startable card while a worker is free. A PR waiting in the merge queue is a state, not an alarm. This is the design. Today's alarm code still has the older line types, so check `tools/worker-alarm` before assuming it.

## 1. Alarms
Earlier fixes (each moved a threshold, key or cap; none defined a fault, ADR 0124 Context):
- #1067 (09c2e7bc) OLD PR line over 4 h. Approved PRs wait by design in the one-at-a-time merge queue, so it fired on normal waits: 97% of 2759 alarm events in 24 h (ADR 0124). Later patched by #1358 (c68e6f0e, skip approved PRs until 12 h) and #1494 (0afc3f82, count from first approval).
- #684 (lesson 684) alarm read a counter that only goes up, so it never cleared.
- #1064 (cf0223b5) one NO CARDS key per worker made 19 of 36 daily streaks (lesson 1064).
- #1368 (ae52a016), #1179 (6ccb92b4) keys held changing counts, so one fault looked like many (lessons 1368, 1179).
- Flow line: #1654 (a3b9ecd2) shipped actions that a oneshot unit killed (lesson 1654); #1663 (9fab529b) actions ran on the edge only and never retried (lesson 1663).
- #1668 (f3959543) idle alarms counted lock-held ticks as free workers and used a limit under the 180 s settle gate (lesson 1668).
Why they failed: a threshold tune cannot separate fault from normal wait. Alarms were also added where the pipe was slow (lesson 1395: four times the alarm fired right and the workers stayed idle until the pipe itself changed).
Trigger: any normal wait that passes a limit, or a log row that carries no verdict.
Root cause: no definition of a fault, and no single fact to compare against (ADR 0124).

## 2. Idle workers
Earlier fixes:
- #612 usage cap at 90% left all workers idle with 27 cards queued; fixed by default cap 101 (lesson 612, RCA 0021).
- #614 early return on "limits" hid idle + work waiting (lesson 614).
- #1061 (08d7f7fa) scorecard counted idle with no queue; now reads `queued_ok` (lesson 1061).
- #1538 (8299ddd8) guessed merge-backlog from letters, but the row had no counts (lesson 1538); #1572 (17b4ae9f) made the router write the cause itself (lesson 1572).
- #1630 (464a97da) skipped ticks wrote no row, so 58 min showed as no-data (lesson 1630).
- #1668 see above.
Why they failed: "idle" folds six causes (no startable card, blocked, parent of open sub-cards, manager label, paused, error), and the alarm guessed from counts. The router's own `why()` was right in all 398 ticks checked (plan assignment-one-source); the gap is card supply plus a log that lost the cause.
Trigger: queue empty or all queued cards held by a review route, a paused router, or a skipped tick.
Root cause: the cause is known at the router but is dropped or inferred downstream. Fix pattern: name the cause where the verdict is made (lesson 1572).

## 3. Workers with no card
Earlier fixes:
- #953 (b570a8fe) NO CARDS alarm files standing work; #1064 one fleet key.
- #939 (f47ed196) router logs why workers sit in no-cards.
- #1669 (fc31d2ff) reaper stops a route whose card left Now (lesson 1669).
- Older, same shape: RCA 0014 (Now had four writers; the 0007 fix tied only one).
Why they failed: the Now column is derived. Each tick `route-act status` writes a task line, then `board sync-now` derives Now from task lines (fresh 900 s) plus the 0094 grace period. Any stale line demotes the card (plan assignment-one-source). About 7 stores hold worker -> card and disagree.
Trigger: a stale or missing task line, a second Claude user's state dir, or a card moved by hand.
Root cause: many writers for one fact. Removing writers (ADR 0124) is the fix; aligning them failed twice (RCA 0014).

## Open
- ADR 0124 is "proposed": no behaviour has changed yet. The mismatch counter must show 0 for a day before consumers move.
- I could not read the card bodies (private board, 404); evidence is from the repo only.
