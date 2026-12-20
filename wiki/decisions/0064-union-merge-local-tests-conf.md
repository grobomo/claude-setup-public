# 0064 Union merge for tools/local-tests.conf (#485)
<!-- Index: 0064 Union merge for tools/local-tests.conf (#485) || superseded by 0065 -->

Status: superseded by 0065 (2026-12-14)

## Context
PRs 279, 282, 285, 286 each appended a test-map line at the end of `tools/local-tests.conf` and conflicted on rebase.

## Options
A. `.gitattributes` `merge=union` for the file (as for `wiki/lessons.md`, #278).
B. A `conf.d/` directory, one file per test.
C. Do nothing; resolve by hand.

## Choice
A.

## Why
- One line in `.gitattributes`; the file format and `tools/run-local-tests` stay as they are. B needs a runner change, a migration of 225+ lines and a change to `test_no_orphan_tests`.
- Every entry is one self-contained line, so union's known flaw (it drops the blank line between entries) cannot glue entries together.
- Source: gitattributes(5), "union": takes lines from both sides, in that order. Same driver as decision for lessons (#278).
- Limit: GitHub's PR mergeability check ignores merge drivers, so the PR page may still say "conflicts". Local rebase and merge, which the router and fix runs use, apply it. Duplicate lines are harmless: the runner de-duplicates commands.
- Risk: two branches adding the same prefix with different commands both survive; that is correct (both tests run).
