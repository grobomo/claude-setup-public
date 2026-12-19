# 0065 Local test map: one file per test (#489)
<!-- Index: 0065 Local test map: one file per test (#489) || accepted, supersedes 0064 -->

Status: accepted 2026-12-14. Supersedes 0064.

## Context
0064 used `merge=union` on `tools/local-tests.conf`. It works for local merge and rebase, but GitHub's PR page ignores merge drivers, so nearly every worker PR (each appends a line) showed CONFLICTING and needed a manual rebase (PR 286, twice, 2026-12-14).

## Options
A. Keep union (0064); accept the false CONFLICTING.
B. Split into `tools/local-tests.d/*.conf`; a new test is a new file.
C. One conf per area only (still shared files).

## Choice
B. The runner reads every `tools/local-tests.d/*.conf` (sorted), plus the old `tools/local-tests.conf` if it exists, so open PRs that still append there keep working.

## Why
- Two PRs that add different files never touch the same path, so GitHub has nothing to conflict on. C would shrink the problem, not end it.
- Same line format; the runner change is about 15 lines. Before and after, `--list` over all 161 prefixes gives the same 140 commands.
- Source: gitattributes(5) merge drivers are applied by git only; GitHub's mergeability check is its own merge (observed on PR 286).
- `test_no_orphan_tests.sh` now reads the directory.

## Follow-up (protected path, for the user)
`.github/workflows/test-modules.yml` `paths:` lists `tools/local-tests.conf`. Add `"tools/local-tests.d/**"` so a PR that only adds a conf file still triggers CI.
