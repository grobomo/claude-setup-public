<!-- Index: clock/user-jobs-fast.d README || 1-min lane for user clock jobs, run first by cleanups.timer (#2596) -->
# Clock user jobs, fast lane

The 1-minute lane of [../user-jobs.d](../user-jobs.d/README.md) (decision 0198, #2596). `run-cleanups.sh` runs it as its FIRST job, `clock-user-fast` (every 60 s, 5 min timeout), with CLOCK_JOBS_DIR set to this dir and CLOCK_STATE_DIR to `~/.local/state/claude-setup/clock-user-fast`. Jobs run in list order, so a slow cleanup never delays this lane.

One tick here is 1 min. A job whose old timer ran more often than every 15 min goes here, with `every` set to its old period in minutes (a 3-min timer gets `every: 3`). Slower jobs stay in user-jobs.d (one tick = 15 min).

Manifests here use only `every`, never `at`: a daily job belongs in user-jobs.d. `tests/clock/test_user_jobs_budget.py` refuses an `at` manifest here and checks the worst tick fits the 5 min timeout.

Format, pain lines and tests: the same as user-jobs.d. Each job names itself on its line 2 (`# Clock user job (#N): ...`); `tests/test_readmes_name_their_parts.sh` mode `jobs` checks it. To list them: `CLOCK_JOBS_DIR=modules/clock/user-jobs-fast.d python3 -I modules/clock/jobs.py --list-jobs`.
