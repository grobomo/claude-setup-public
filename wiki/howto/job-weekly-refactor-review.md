# Job: weekly-refactor-review
<!-- Index: Job weekly-refactor-review || Friday refactor review: one card per repeated-code spot (#3982) -->

Status: built in PR #3588 (card #3982); check that PR is merged before relying on this page. Code: `modules/clock/user-jobs.d/weekly-refactor-review`.

- What it does: finds python functions of 6+ lines whose bodies are identical (same ast, docstring ignored) in 2 or more places under `tools/` and `modules/`, and files one card per spot (at most 3, most duplicated lines first) proposing one shared helper. Behavior must stay the same.
- When: daily at 04:30 America/Chicago; it does nothing unless it is Friday.
- Reads: the .py files of the repo checkout. Writes: up to 3 cards (`tools/board add Queued`, label worker-ok).
- Log: the cleanups journal (`journalctl --user -u cleanups.service`); a failed run is also logged by `cleanups-failed.service`.
- Turn off: remove `NAME.json` from `modules/clock/user-jobs.d/` in a reviewed PR (the clock lists jobs by their json file); nothing else needs a stop.
- Card: #3982 (plan dl-7e667557, part of #1728).
