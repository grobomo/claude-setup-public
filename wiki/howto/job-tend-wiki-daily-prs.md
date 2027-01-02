# Job: tend-wiki-daily-prs
<!-- Index: Job tend-wiki-daily-prs || owner loop (hourly) for open wiki-daily PRs (#4329) -->

Status: built (#4329, RCA 0095). Source of truth is the code: `modules/clock/user-jobs.d/tend-wiki-daily-prs`.

- What it does: lists open PRs whose branch starts `wiki-daily-`. One older than 24 h (`TEND_WIKI_DAILY_MAX_AGE_H`) is closed with a reason. One that conflicts or is behind main is rebased onto origin/main and force-pushed with lease, or, if the rebase stops, regenerated from current main (`update-wiki-daily --regen`, #4947) and force-updated instead of closed.
- When: every 4th user-job tick (hourly) (`tend-wiki-daily-prs.json`), a clock user job (`modules/clock/user-jobs.d/README.md`).
- Reads: open PRs through `gh pr list`. Writes: a temp work dir, the PR branch, a PR close.
- Failure: a gh failure logs one line and exits 0; the next tick tries again.
- Log: the cleanups journal (`journalctl --user -u cleanups.service`).
- Related: `wiki/howto/job-update-wiki-daily.md` (the job that opens these PRs).
