# tests/
<!-- Index: tests/ README || how to run tests, naming, groups (#2385) -->

About 440 files. Most are `test_*.sh` (bash) or `test_*.py`
(run with `python3 -I`). Each test prints `ok` or `FAIL` lines
and exits 1 on failure.

## Run one test

    bash tests/test_NAME.sh
    python3 -I tests/test_NAME.py

Run from the repo root. Tests build throwaway copies under a
temp dir; never run them against live services.

## Run what a branch needs

`tools/run-local-tests` runs the tests for the files you
changed (vs origin/main), then shellcheck. Use `--list` to
print the commands without running them.

The map is `tools/local-tests.d/*.conf`: one line per rule,
`PATH-PREFIX<TAB>COMMAND`. If a changed file starts with the
prefix, the command runs once. A test must be named in a conf,
the CI workflow, or `tools/ci-only-tests.txt`, else
`tests/test_no_orphan_tests.sh` fails. A map line ending
`# local-only` also runs in the pre-push hook.

## Naming rules

- `test_VERB-OR-AREA_what.sh`: first word is the group below.
- Verb first for the tool under test: `test_check_X` tests
  `tools/check-X`.
- A README test is `test_AREA_readme.sh` and checks the module
  README names every file.
- Prove a test with a mutation: `tools/run-mutation`.

## Fixtures

Sample input lives in `tests/fixtures/` (and
`tests/hooks/fixtures/`). A test copies what it needs to a temp
dir and edits the copy. `tests/ci-not-run.d/` holds notes on
module tests that CI does not run. `tests/lib/` has shared
helpers.

## Groups (by file-name prefix)

- `test_route_*`: the card router and its routes.
- `test_check_*`: the check-X tools and health checks.
- `test_merge_*`: merge gates and self-merge.
- `test_board_*`: the todo board and cards.
- `test_run_*`: worker and run handling.
- `test_secretary_*`: the secretary.
- `test_report_*`: reports and summaries.
- `test_worker_*`: worker setup and alarms.
- `test_pain_*`: pain-point records.
- `test_install_*`: installers.
- `test_measure_*`: measuring scripts.
- `test_queue_*`: the queue and its steps files.
- `test_harness_*`: the test harness.
- `test_gh_*`: GitHub helpers.
- `test_card_*`: card text and images.
- `test_retire_*`: retiring old files.
- `test_comms_*`: the comms app.
- `test_clock_*`: clock and timers.
- `test_ci_*`: CI checks.
- `test_approval_*`: the approval queue.
- `test_deploy_*`: deploys.
- `test_failover_*`: failover.

## Subdirectories

- `clock/`, `cutover/`, `deadman/`, `failover/`, `harness/`,
  `hooks/`, `hub/`, `ingest/`, `live/`, `pain/`, `phase5/`,
  `restore/`, `runner/`, `sync/`, `watchdog/`: tests for
  that area, with their own fixtures.
- `fixtures/`: shared sample data.
