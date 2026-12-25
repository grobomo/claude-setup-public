# master-log-part-silent

Daily check (#2967, part of #1728) for rule 2 of [the master-log plan](../../../wiki/plans/master-log.md) ("every part writes lines"): a part that has a rules file or a writer call in the repo but no master-log line in the last 7 days gets one level 2 line `guard.part-silent` (subject = the part).

- `check-silent-parts.py`: the check. Parts come from `modules/pain/master-log-rules/*.json` and from writer calls under `modules/` and `tools/` (test folders skipped). It reads `master.jsonl` and `master.jsonl.1`. `--dry-run` prints the silent parts and writes nothing. A missing or unreadable `master.jsonl` exits 2 with no line.
- It also writes one level 2 line `guard.unruled` (subject `PART KIND`) per level 2+ kind in the window with no rule in its rules file; a `repeat` line counts as its `of` kind (#2992).
- Run by the clock job `modules/clock/user-jobs.d/check-silent-parts` daily at 04:45.

## First-time steps

Nothing to install: the clock picks up the job. To try it by hand: `python3 -I check-silent-parts.py --dry-run`.

## A part that is quiet on purpose

Mark one of its rules `"expected": true` in its rules file. Then this check skips it and the baseline's gone-quiet check watches it instead. A part that only logs failures (it is quiet when healthy) is the usual case: either mark it or accept the daily line.

Test: `bash tests/test_master_log_part_silent.sh`.
