# RCA: a merged PR with a "Test" heading reached Verify with no steps, plus a hand alert (#4549)
<!-- Index: RCA: merged PR test heading not read as Verify steps || fixed in #4549, part of #1728 -->

## Symptom
merged PR card in Verify with no steps plus a hand alert asking for test steps.
Read from the code at main before #4549: test_section in tools/route-merge-green-prs matched only a heading starting "How to test". A body whose steps sat under "## Test", "## Tests" or "## Testing" moved its card with `--no-test`, and the sweep queued a secretary alert "#N merged, needs test steps" asking the manager to post steps by hand (board verify N --test FILE).
Numbers: of the last 200 merged PRs (gh pr list --state merged --limit 200), 197 bodies have a "How to test" heading, 84 have "## Test", 57 "## Tests", 0 "## Testing". 139 of the 141 with Test/Tests also have How to test.

## Timeline
- #451: the sweep posts the How to test section as Verify steps; a missing one queues an alert.
- 2026-12-31: planner draft dl-b95199ed (part of #1728) asks for the other heading forms and no hand alert.

## Cause chain (5 whys)
1. Why no steps? The heading match was one fixed phrase.
2. Why one phrase? The PR template says "## How to test", so only that form was tested.
3. Why an alert? A missing section was treated as a manager chore, which the user ruled out (no work by hand, #1728).
4. Why did the alert stay? Its test (tests/test_route_merge_green_prs.sh "secretary alert queued") pinned it as wanted.
5. Why not caught? No signal counts alerts that ask for hand work.

## Why tests missed it
The tests used only "## How to test" bodies; no case had another heading form.

## Why nobody noticed sooner (missing alarm?)
The alert looked like normal work in the manager queue; nothing flags alerts that ask for a manual step.

## Fix
test_section takes the How to test section first (it wins: most bodies put test output under "## Test"), else the first Test, Tests or Testing heading with text (whole heading, any case, so "Test output" does not count). With none: still `board verify --no-test`, the reason names the headings, one sweep log line, no secretary alert.

## Prevention
tests/test_merge_sweep_test_headings.sh: one case per heading form, the order cases, and a no-heading case that fails on any add-local call. Mutations removing the Test form print CAUGHT.
