# 0023: auto-review blind to a body-only fix; fix runs wasted
<!-- Index: RCA 0023: auto-review blind to a body-only fix (#635) -->

Found: 2026-12-15, card #635 (seen on PR 405 / card #594).
Fix: this PR (#635).

## Symptom
The auto-review asked for a PR-body change only (a lesson/source
waiver sentence; grade-worker-pr said lesson FAIL). The worker
edited the body and nothing else. No new review ran. The router
kept starting fix runs until the cap (2 runs wasted) and the
manager merged by hand.

## Cause chain (5 whys)
1. Why no new review? The router runs one review per
   (PR, head commit): `reviews` primary key, file
   `pr-N-HEAD12.md`.
2. Why head only? The review was designed around pushes (#239,
   #432); a body edit was not thought of as a change.
3. Why did the verdict not clear? The saved file is of the old
   head, so self-merge-pr `--saved-review` kept reading the old
   "changes" verdict; the router still saw a "changes" ask.
4. Why could the worker not satisfy the machine check? The
   grader had no way to say "no lesson/source needed here";
   only a lesson file, decision record, URL, `man X` or
   "command output" passed. The reviewer rubric called both a
   Nit, so the two checks disagreed.
5. Why was this not caught? No test had a PR whose body
   changed while its head did not.

## Fix
- The review key is head + 8 hex of the body hash
  (`bodytag`, from route-prs): file
  `pr-N-HEAD12-BODY8.md`, reviews row `head-BODY8`. The same
  rule is in route-prs, review-worker-pr and self-merge-pr.
- A body-only edit after a "changes" verdict counts as the
  answer (5 min gap, as a push does, #506).
- grade-worker-pr accepts a line starting `Lesson: none because
  REASON`, `Source: none because REASON` or
  `Lesson/source: none because REASON` (a reason is required).

## Limits
- Any later body edit (by anyone) triggers one new review,
  at most 1 per card per hour (the existing gap).
- The merge pins the head commit (`--match-head-commit`), not
  the body; a body edit between the gate and the merge call
  is not caught (a window of seconds).
