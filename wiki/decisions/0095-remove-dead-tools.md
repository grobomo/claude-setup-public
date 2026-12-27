# 0095: Remove tools that nothing calls (#1023)
<!-- Index: 0095: Remove tools that nothing calls (#1023) || proposed -->

Status: accepted 2026-12-27 (manager, follows #3402: the tool is gone from main, wiki/plans/priority-field.md:26); was proposed.

## Context
Card #1023 asked for files in tools/ that no other file, timer or doc names, with grep proof. Method: for each tracked file in tools/ (not local-tests.d, which is data read by tools/run-local-tests), `git grep -F` of its name and its module stem, ignoring its own test, its own local-tests.d line, and history pages (lessons, rca, plans, decisions). No timer, unit, module script or workflow names any of the four below; each is named only by its own test and by prose.

Tools, callers, mentions:
- copy-priority-labels-to-field:
  no callers; plans only.
- check-test-env-leaks:
  no callers; lessons 769, 777.
- report-idle-minutes: no callers
  (score-manager.py has its own
  idle_minutes); plan
  auto-refill-queue.
- write-gsu-install-plan:
  no callers; plan gsu-per-worker
  (manager runs it by hand).

## Options
1. Delete all four.
2. Delete only the one whose job is finished.
3. Keep all, with a record.

## Choice
Option 2. `copy-priority-labels-to-field` was a one-shot migration, run 2026-12-10 (126 set, 1 kept, see wiki/plans/priority-field.md). Its job is done and git history keeps it. The other three are deliberate on-demand tools run by hand by the manager or a worker, documented as such; they stay. (check-wiki-links.py, draw-shadow-redo, link_paths.py etc. have a caller and are not dead.)

## Why
A finished migration only invites accidental re-runs. On-demand tools are not dead just because no timer runs them.

## Consequences
- Its test and local-tests.d lines go with it.
- If L1 auto-triage (wiki/plans/l1-auto-triage.md) needs the `setIssueFieldValue` call, take it from git history.
