# Plan: CI health loop (#960, part of #742)
<!-- Index: CI health loop: an agent watches CI and files fixes (#960) -->

Goal (user, #742): CI is improved again and again by an agent that watches it.
Loop: measure -> file the worst problem as a worker card -> next run checks
whether the fix helped -> repeat.

## Design

One script, `tools/report-ci-health`, run daily with `--file` by
`ci-health.timer` (user timer, 06:30). Without `--file` it only prints.

1. **Measure.** `gh api` lists the completed runs of the last 7 days, then
   the jobs of each run with `filter=all`, so reruns (earlier attempts) show
   up. At most 300 runs (`CI_MAX_RUNS`), so a day costs at most ~300 calls.
   Unit = "WORKFLOW / JOB". Numbers per unit: finished attempts, failure
   rate on main, flaky count, median and p90 duration, median queue wait.
2. **Flaky** (definition from arXiv 2602.02307): the same head sha has both
   a passed and a failed attempt of the job. Cancelled and skipped attempts
   do not count.
3. **Thresholds** (constants at the top of the script, one place): flaky
   >= 2 in 7 days; failure rate on main > 10 % (needs 5 finished attempts
   on main); p90 > 15 min.
4. **File.** Over a threshold -> `board add Queued "[L2] Plan: CI: UNIT: ..."
   --label worker-ok` with the numbers and links to failed jobs. Only the
   worst unit per day (most thresholds, then flaky, then failure rate), so
   the queue is not flooded. No twin: units whose key appears in the title
   of an open (not Done) card are skipped; the next worst is taken.
5. **Trend.** Each `--file` run appends its numbers to
   `STATE_DIR/ci-health.jsonl`. The report shows the snapshot that is 6 to
   14 days old ("was ..."). The same file remembers filed cards. When such a
   card is closed and the job is still over a threshold and not better on
   the metric that was filed, one comment goes on the card (once).
6. **Schedule.** A daily user timer in `modules/claude/continuous-work`,
   installed by `install-continuous-work.sh`. The standing-work page
   (#953) is not on main yet; moving the entry there later is a small change.

## Why this shape

- Reruns need `filter=all`; the plain run conclusion hides a flaky job.
- Prior art (n8n template 19072, Kestra flaky detector, Airflow
  analyze_e2e_flaky_tests.py) is too heavy for one repo; only the
  definitions are reused (rule 7).
- Report-only by default: safe to run by hand; only `--file` has effects.
- The twin check reads `board list` titles, so it needs no new state.

## Tests

`tests/test_report_ci_health.sh` with recorded gh JSON in
`tests/fixtures/ci-health/` and fake gh/board/secretary: report numbers and
width, flaky, filing, one card per run, no twin, trend, closed-card
comment, thresholds, gh failure. Each check has a mutation.

## Not done here

Per-test (not per-job) flakiness, and a PR-level view of CI cost.
