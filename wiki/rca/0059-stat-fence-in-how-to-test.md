# 0059: a lone "stat" fence in How to test made board verify refuse the PR
<!-- Index: RCA 0059: lone lowercase stat fence in How to test (grade-worker-pr fix_stat accepted only STAT, (stat), git diff --stat) || seen 4 times: PR 1417, 3037, 3491, 3724 (#4139, part of #1728) -->

Part of #1728.

## Symptom
4 PRs (1417, 3037, 3491, 3724) ended with a fenced block holding only "stat" after "Tap ok if it works, problem if not.". --fix-stat left it and added a second stat block above How to test. Board verify refused the body.

## Cause chain
1. Workers get the word from the route-start prompt: "`git diff --stat`" in the PR body list. A worker writes a placeholder "stat" at the end, meaning to fill it later.
2. fix_stat only knew the placeholders STAT, (stat), git diff --stat (exact case), so "stat" was not found and a new block was added.
3. --preflight passed: stat_problem only compares stat rows to the files; it never looked at how a stray fence sits in How to test.
4. Nothing checked that How to test is steps only.

## Fix
- fix_stat takes a lone stat placeholder in any case; one inside How to test is removed (with its fence) and the block goes above the heading.
- The stat check (so --preflight) FAILs when How to test holds a code fence.
- Test: tests/test_grade_worker_pr_stat_fence.sh, with two mutants (tools/run-mutation).
- The prompt wording is not changed: it is correct; the gap was the grader.
