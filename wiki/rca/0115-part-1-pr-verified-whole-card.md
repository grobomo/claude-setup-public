# RCA: a part-1 worker PR moved its whole card to Verify
<!-- Index: RCA: a part-1 worker PR moved its whole card to Verify || #4511 -->

## Symptom
PR #4006, titled "#4466 Worker reviews part 1: ...", merged and the sweep ran board verify 4466. The card left the worker queue for Verify, so its later parts could not be started by any worker (one card, at least one part blocked until the manager noticed).

## Timeline
- PR #4006 merges; tools/route-merge-green-prs skip_verify sees a lead "#4466" and no "(part of #N)" or "(PR n of m)", returns None, and verifies #4466.
- Card #4511 (planner draft dl-f3d2e67b) files the fix.

## Cause chain (5 whys)
1. Why did #4466 go to Verify? skip_verify returned None for its title.
2. Why None? It knows only two partial forms: "(part of #N)" and "(PR n of m)"; "part 1" is neither.
3. Why did the worker write "part 1"? Nothing told it the accepted forms; the preflight grader did not check titles or Plans for part numbers.
4. Why one loose form is enough to break it? The sweep reads only the title, and its default for a lead #N is "whole card done".
5. Why nothing healed it? The #1760 heal step only re-verifies sub-cards; it had no case for a card verified too early.

## Why tests missed it
tests/test_skip_verify_pr_n_of_m.py had no title with a bare "part N".

## Why nobody noticed sooner (missing alarm?)
No signal compares a merged PR's part number with the card's column; a card in Verify looks normal.

## Fix
- skip_verify: a lead title naming "part N" (no "of M", or N below M) is partial; "part M of M" verifies.
- heal_part_of: a part-N PR merged in the last 24 h whose lead card sits in Verify gets the card moved back to Queued, once per PR, with one log note.
- grade-worker-pr --preflight: a Plan (or GRADE_TITLE) naming "part N" without "(part of #N)" or "(PR n of m)" is refused, and both accepted forms are printed.

## Prevention
The grader stops the loose form before review; the sweep keeps one title rule and heals a miss within an hour. Tests: tests/test_skip_verify_pr_n_of_m.py, tests/test_grade_worker_pr_part_n.sh.
