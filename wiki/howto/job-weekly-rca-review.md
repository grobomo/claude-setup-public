# Job: weekly-rca-review
<!-- Index: Job weekly-rca-review || Tuesday RCA review: one Parked card per missing check (#4025) -->

Status: built (#4025). Code: `modules/clock/user-jobs.d/weekly-rca-review`, runner `tools/run-rca-review`.

- What it does: on Tuesday starts `tools/run-rca-review` as a transient user unit. It hashes each file in `wiki/rca`; for an unseen or edited RCA a read-only reviewer greps the hooks, tests and clock jobs and reports missing checks. Each one becomes a Parked card citing the RCA. Twins of open cards are skipped. At most 5 RCAs per run.
- When: daily at 05:00 America/Chicago; it does nothing unless it is Tuesday.
- Reads: `wiki/rca`, a state file of hashes. Writes: Parked cards (`tools/board add`).
- Log: the cleanups journal (`journalctl --user -u cleanups.service`); a failed run is also logged by `cleanups-failed.service`.
- Turn off: remove `weekly-rca-review.json` from `modules/clock/user-jobs.d/` in a reviewed PR.
- Card: #4025 (part of #1728).
