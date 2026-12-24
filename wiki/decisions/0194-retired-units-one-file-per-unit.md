# 0194 Retired units: one file per unit in retired-units.d (#2568)
<!-- Index: 0194 Retired units.d || accepted, supersedes 0191 -->
Topics: testing

Status: accepted 2026-12-23. Supersedes 0191 (which stays as written).

## Context
Every timer fold appended a line to `retired-units.txt`, so two open fold PRs edited the same file and the later one conflicted or dropped a line (#2563, #2556). Same problem as 0065 (local-tests.d) and 0176 (allowlist.d).

## Options
A. Keep one file, rebase by hand.
B. `modules/claude/continuous-work/retired-units.d/OLD`, one file per unit, same line format `OLD NEW CARD`.

## Choice
B. All readers (install-continuous-work.sh, install-worker-user-units.sh, tools/write-qa-notes) read every file in the folder. tests/test_retired_units_d.sh checks each file is one line whose first word is the file name. The split rules in tools/route-start tell a fold card to add its own file and test.

## Why
- Different files never conflict (0065, 0176); the same idea is used by GitLab's changelog entries (one file per change) and towncrier news fragments.
- A file is deleted only by a visible, deliberate change, so a line cannot vanish by an unrelated edit.
- Rule 7 community check: not done (no Reddit access; not a practice question).
