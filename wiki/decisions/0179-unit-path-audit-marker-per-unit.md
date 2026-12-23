# 0179 Unit PATH audit: a marker line in each unit (#2174)
<!-- Index: 0179 Unit PATH audit: a marker line in each unit (#2174) || accepted -->
Topics: testing deploy-and-services

Status: accepted 2026-12-22.

## Context
The audit test kept every unit in one long NEEDS line, so two PRs adding units always conflicted (PR 1887 vs 1886). Same class as 0065 (test map) and 0176 (allowlist.d).

## Options
A. Keep the list; ask workers to rebase.
B. One list file per unit (new shared dir, extra file per unit).
C. A marker comment inside each .service file.

## Choice
C. `# path-audit: needs` (PATH line exactly once) or `# path-audit: ok REASON`. The marker lives with the unit, so a new unit touches only its own file, as 0065 does for tests.

## Why
No shared file, no extra file. An unmarked unit still fails. The stale-entry check is gone: a marker cannot outlive its unit.
