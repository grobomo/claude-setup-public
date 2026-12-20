# 0012: browser checks showed one failure per ship
<!-- Index: RCA 0012: browser checks showed one failure per ship -->

Found: 2026-12-12 00:53 CST, by the Stop hook self-review
(#188: the #133 ship failed 3 times in a row).

## Symptom
Three ships in a row (about 20 min each) failed the CI job
take-screenshots, each on a different check. The last
failure, "#176 Create below the fold" (606.9 > 600 px), did
not happen on the next run.

## Cause chain (5 whys)
1. Why three ships? Each run showed only the first failed
   check: take-screenshots.py stopped at the first
   `raise SystemExit(...)` (74 of them).
2. Why not found locally? The browser checks need Chrome,
   which only CI has, so CI was the only place to see them.
3. Why the flaky #176 check? The new-issue form shows the
   Project row until /api/labels returns, then hides it
   (fewer than 2 projects). The check measured at a random
   moment of that race.
4. Why did 4 rows of details only just fit? The size was
   picked without the Project row shown (the best case).

## Why tests missed it
The string checks only see that the code is served; layout
and timing exist only in a real browser.

## Fix
- take-screenshots.py: every check calls `fail(msg)`, which
  records and goes on; an error inside a mode ends only that
  mode. At the end it lists all failures and exits 1. One CI
  run now shows everything.
- #176 check: shows the Project row and measures in one
  step (the worst case), so the race cannot change it.
- Details box: 3 rows (test NB1), so Create fits with the
  Project row shown.
