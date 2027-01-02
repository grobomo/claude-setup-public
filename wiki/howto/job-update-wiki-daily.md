# Job: update-wiki-daily
<!-- Index: Job update-wiki-daily || daily wiki update from the PRs merged that day (#3967) -->

Status: built (#3967). Source of truth is the code: `modules/clock/user-jobs.d/update-wiki-daily`.

- What it does: finds the PRs merged since the last merged wiki-daily PR was opened (so a missed day is caught up, #4947), names the wiki pages they touch, and has one `claude -p` run update only those pages in one PR (`wiki-daily-DATE`). It never edits code; any file outside the page list is reverted. Nothing to update: no PR, and the log line `wiki-daily: nothing to update`.
- Which pages: the nearest module README of each changed file, and every `wiki/howto/` page whose text names the changed file. So a job page that names its job file is updated by the PR that changes the job. A job page must therefore not copy text from another page.
- Owner loop: moved to the hourly job `tend-wiki-daily-prs` (#4329, RCA 0095; `modules/clock/user-jobs.d/tend-wiki-daily-prs`). A `wiki-daily-*` PR open over 24 h (`TEND_WIKI_DAILY_MAX_AGE_H`) is closed with a reason; one that conflicts or is behind main is rebased onto main and force-pushed with lease, or, if the rebase stops, regenerated: `update-wiki-daily --regen BRANCH` redoes the run from current main and force-updates the branch (RCA 0223, #4947); it closes the PR only when no page is left to change. While a `wiki-daily-*` PR is open no second one is made. A failure logs one line.
- PR title: ends `(part of #N)` so approve-pr accepts it (#4317, RCA 0093). N is `UPDATE_WIKI_DAILY_CARD`, default 3967; set it to move the bot's PRs to another card.
- When: daily at 22:30 America/Chicago (`update-wiki-daily.json`), a clock user job (`modules/clock/user-jobs.d/README.md`).
- Reads: merged PRs through `gh pr list`, the pages in the list. Writes: a worktree branch, one PR; a transient user unit does the long part.
- Log: the cleanups journal (`journalctl --user -u cleanups.service`); a failed run is also logged by `cleanups-failed.service`.
- Turn off: remove `NAME.json` from `modules/clock/user-jobs.d/` in a reviewed PR (the clock lists jobs by their json file); nothing else needs a stop.
- Card: #3967 (part of #1728).
