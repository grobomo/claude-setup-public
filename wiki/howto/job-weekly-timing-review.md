# Job: weekly-timing-review
<!-- Index: Job weekly-timing-review || Wednesday timing review: one card per slow spot (#3969) -->

Status: built (#3969). Code: `modules/clock/user-jobs.d/weekly-timing-review`.

- What it does: runs the `tools/measure-*` tools (ci-per-merge, merge-wait, reply-wait, worker-busy) and `tools/report-clock-job-times`, ranks the numbers, and files one card per top slow spot (at most 3) with the numbers and a proposed speed-up. A step whose tool printed no number gets no card. Titles and bodies name the unit (CI min, wait min, idle min, p95 min), since the top 3 are not comparable by number. A card the board refuses as a twin (exit 3) is skipped; any other error ends the run (#4002).
- When: daily at 04:15 America/Chicago; it does nothing unless it is Wednesday.
- Reads: the measure tools' output. Writes: up to 3 cards (`tools/board add Queued`, label worker-ok).
- Log: the cleanups journal (`journalctl --user -u cleanups.service`); a failed run is also logged by `cleanups-failed.service`.
- Turn off: remove `NAME.json` from `modules/clock/user-jobs.d/` in a reviewed PR (the clock lists jobs by their json file); nothing else needs a stop.
- Card: #3969 (part of #1728).
