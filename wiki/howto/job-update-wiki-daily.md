# Job: update-wiki-daily
<!-- Index: Job update-wiki-daily || daily wiki update from the PRs merged that day (#3967) -->

Status: built (#3967). Source of truth is the code: `modules/clock/user-jobs.d/update-wiki-daily`.

- What it does: finds the PRs merged today, names the wiki pages they touch, and has one `claude -p` run update only those pages in one PR (`wiki-daily-DATE`). It never edits code; any file outside the page list is reverted. Nothing to update: no PR, and the log line `wiki-daily: nothing to update`.
- Which pages: the nearest module README of each changed file, and every `wiki/howto/` page whose text names the changed file. So a job page that names its job file is updated by the PR that changes the job. A job page must therefore not copy text from another page.
- Owner loop (#4063, RCA 0037): each run first looks after its own open `wiki-daily-*` PRs. One open over 24 h (`UPDATE_WIKI_DAILY_MAX_AGE_H`) is closed with a reason; a younger one that conflicts is rebased onto main once and force-pushed with lease, or closed if the rebase stops. A failure there logs one line and the run goes on.
- PR title: ends `(part of #N)` so approve-pr accepts it (#4317, RCA 0093). N is `UPDATE_WIKI_DAILY_CARD`, default 3967; set it to move the bot's PRs to another card.
- When: daily at 22:30 America/Chicago (`update-wiki-daily.json`), a clock user job (`modules/clock/user-jobs.d/README.md`).
- Reads: merged PRs through `gh pr list`, the pages in the list. Writes: a worktree branch, one PR; a transient user unit does the long part.
- Log: the cleanups journal (`journalctl --user -u cleanups.service`); a failed run is also logged by `cleanups-failed.service`.
- Turn off: remove `NAME.json` from `modules/clock/user-jobs.d/` in a reviewed PR (the clock lists jobs by their json file); nothing else needs a stop.
- Card: #3967 (part of #1728).
