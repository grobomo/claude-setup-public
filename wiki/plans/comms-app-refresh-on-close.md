# Plan: refresh list when the new-issue box closes (#170)
<!-- Index: List refreshes when the new-issue box closes (#170) || live -->

Status: done 2026-12-11 (#170).
User: after making an issue, the list should show it at the top, with the drop animation, without tapping refresh. Do it on every close of the box, whether or not an issue was made.

Today (serve-comms-app.py):
- help.js `shut()` hides the box; no event.
- after Create, help.js sends `issuecreated`; app.js runs `load()` (no animation, may show the cached list first).

Change:
1. `shut()` sends a `newclosed` event.
2. app.js: on `newclosed`, run `load(1)` (fresh list, drop animation).
3. Keep `issuecreated` -> `load()` for "Create and add another" (box stays open).

Why it is enough: any gh write clears the server list cache, so `load(1)` right after Create gets the new issue (gh lists via GraphQL, not search, so no index lag).

Tests: string checks (shut sends newclosed; listener calls load(1)); CJ syntax check.
Mutants: no dispatch in shut; listener calls load() not load(1).
Undo: revert the two lines.
