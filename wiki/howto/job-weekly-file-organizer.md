# Job: weekly-file-organizer
<!-- Index: Job weekly-file-organizer || planned weekly file organizer; slice 1 is the move-reference checker (#3973) -->

Status: planned. The job file does not exist yet. Plan: `wiki/plans/weekly-file-organizer.md` (in PR #3582, card #3973).

- What it will do: keep project files in functional folders and archive stale ones, every week, as reviewed PRs only (never a direct push, never a delete: moves go to `archive/` with a line in `archive/INDEX.md`).
- Built so far (PR #3582): `tools/check-move-references PLAN`, which fails a move plan that leaves a reference to an old path (decision 0271).
- When: Saturday (the weekly reviews hold Sunday, Wednesday and Friday). Planned as `modules/clock/user-jobs.d/weekly-file-organizer`, one worker run per project in `wiki/inventory/projects.md`.
- Reads/writes, log, turn off: filled in when the job lands; the follow-up card must update this page.
- Card: #3973 (slice 2 has its own follow-up card).
