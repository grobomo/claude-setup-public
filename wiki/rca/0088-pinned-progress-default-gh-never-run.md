# RCA: post-pinned-progress crashed on its default gh before its first run (#4279)
<!-- Index: RCA: pinned progress job default gh path never ran || #4279, part of #1728 -->
Topics: workers testing

## Symptom
tools/post-pinned-progress (added in #4270, PR 3833) would crash on its first 10:15 run. cmd_of("PROGRESS_GH", "gh") resolved the default to tools/gh, which does not exist.

## Cause chain (5 whys)
1. Crash. Why: cmd_of built every default as a path under tools/, and gh is on PATH, not in tools/.
2. Why not seen: the one test (tests/test_post_pinned_progress.sh) exports PROGRESS_GH, PROGRESS_BOARD and PROGRESS_SECRETARY as fakes, so the default branch of cmd_of never ran.
3. Why all three were faked: the test must not touch the real board or post; the override was copied to all three commands, though only board and secretary live in tools/.
4. Why review missed it: the diff showed a helper that reads fine; a missing file shows only when the default runs.
5. Why no check: no test runs a tool with its overrides unset, and the job runs from the clock, not the repo, so a first run was the first real run.

## Fix
- cmd_of: the default "gh" is plain gh on PATH; board and secretary stay under tools/.
- The merged-PR list passes -R with the board repo (REPO or board.env), since the clock job does not run inside the repo.
- Test: tests/test_post_pinned_progress_default_gh.sh (PROGRESS_GH unset, fake gh first on PATH, checks the dry run output and the -R argument). Mutation: the old tools/ default fails all three checks.

## Still open
- The pin -> assign rename is a separate card.
