# 0019: main CI red after merging PR 43 (push-only workflow)
<!-- Index: RCA 0019: main CI red after merging PR 43 (push-only workflow) -->

Found: 2026-12-13 21:40 CST, by me (PR 39 showed a failed `comms-app` check for files it never touched).

## Symptom
The `take-screenshots` workflow's `comms-app` job failed on main and on every later PR: shellcheck SC2086 (unquoted `$TP`) and SC1091 (cannot follow `lib/free_port.sh`) in `modules/comms-app/tests/take-screenshots.sh`.

## Cause chain (5 whys)
1. Why red? PR 43 (#271, free test ports) added `$TP` and a sourced lib to take-screenshots.sh; PR 40 (#243) added `$(ls $CP ...)` to test_serve_comms_app.sh (SC2046, SC2012).
2. Why merged red? Both PRs showed only green checks.
3. Why? The red runs were on the code commits (PR 43: 1936e51, 5f89475). The PR head was my later wiki-only commit (lesson move, c4bc63f). A branch `push` run diffs against the previous commit, so the `paths` filter skipped every code workflow on that head; the PR showed only check-wiki and scan-private-data, both green.
4. Why did my review miss it? I checked the head's checks only, not the runs of the code commits.
5. Why did local checks miss it? `tools/ship` shellchecks only changed files, and worker PRs never go through ship.

## Why tests missed it
They did catch it, on the earlier commits; the head commit hid the result.

## Fix
Quote `$TP`; `# shellcheck source=/dev/null` on both sourced lines (CI runs shellcheck without `-x`); replace the `ls` with `find`.

## Prevention
take-screenshots.yml now runs on `pull_request` (diffs against the base, so the head always gets the code checks) and `push` only on main (no double runs). Same change for the other workflows: follow-up card. When reviewing a PR, check `gh run list -b BRANCH` for failures on any commit, not just the head. Lesson: wiki/lessons/271-push-only-workflow.md.
