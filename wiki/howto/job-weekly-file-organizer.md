# Job: weekly-file-organizer
<!-- Index: Job weekly-file-organizer || Saturday file organizer: one card per project, moves only via reviewed PRs (#3973) -->

Status: built in PR #3582 (card #3973), merged 2026-12-29. Code: `modules/clock/user-jobs.d/weekly-file-organizer`. Plan: `wiki/plans/weekly-file-organizer.md`.

- What it does: keeps project files in functional folders and archives stale ones (no change in 90 days, not referenced), as reviewed PRs only (never a direct push, never a delete: moves go to `archive/` with a line in `archive/INDEX.md`). It files one worker-ok card per project in `wiki/inventory/projects.md` (claude-setup-public first); the router starts one worker run per card. Each run writes an OLD NEW plan, passes `tools/check-move-references PLAN` (fails a plan that leaves a reference to an old path, decision 0271), and opens one PR per folder with git mv. It leaves out wiki/decisions, wiki/lessons and files pinned by wiki/queue/*.steps.
- When: daily at 04:30 America/Chicago; it does nothing unless it is Saturday (the weekly reviews hold Sunday, Wednesday and Friday).
- Reads: `wiki/inventory/projects.md`. Writes: one card per project (`tools/board add Queued`, label worker-ok).
- Log: the cleanups journal (`journalctl --user -u cleanups.service`); a failed run is also logged by `cleanups-failed.service`.
- Turn off: remove `weekly-file-organizer.json` from `modules/clock/user-jobs.d/` in a reviewed PR (the clock lists jobs by their json file); nothing else needs a stop.
- Card: #3973 (part of #1728).
