# Run the pain scenarios from a worker account (#1980)
<!-- Index: Run the pain scenarios from a worker account (#1980) || first-time steps, proof of the owner check -->

The `tests/harness/scenarios/pain-*` scenarios (one per RCA page, #1911) check that the pain catalog gives each RCA the right kind, owner and runbook. This page runs them all from a worker account (part of #1728, Phase 3 "Still open").

## First time
1. Be in your clone, on a branch from fresh origin/main (`git fetch`).
2. Needs only `python3` and `bash`. No sudo, no secrets, no network. `podman` is optional: if it is installed the script uses `run-scenario --container`, otherwise it runs host-direct on the stub hub (`modules/hub/stub/hub-stub.py`). Check with `command -v podman`.
3. Run: `tests/live/run-pain-scenarios-worker.sh` (about 1 minute; each scenario takes a slot from the runner limiter, so it waits if all slots are busy).

## Read the result
One line per scenario: `ok NAME Ns` or `FAIL NAME Ns (exit N)` with the last lines of its output, then `N scenarios: P ok, F FAIL`. Exit 0 only when exactly as many ran as there are RCA files `modules/pain/rcas.d/NNNN.json` (#4480; `tests/pain/rca-signals.json` is gone) and all are ok. A skip (no stub, no podman for `--container`) counts as FAIL: a skipped scenario proves nothing. If a new RCA page adds a scenario, the count follows the catalog (#2037); `PAIN_SCENARIOS_WANT` overrides it.

## Prove the check bites
`tests/live/run-pain-scenarios-worker.sh --wrong-owner handoff_missing` gives that kind the owner `nobody` in a temp copy of `modules/pain` (the real catalog is never touched). Expected: only `pain-0009-handoff-missing` is FAIL, all others ok. Pick a kind that belongs to one RCA.

## Options
`--target hub` runs on the real hub store instead of the stub. The script's own test is `tests/test_run_pain_scenarios_worker.sh`.

Source: #1980, #1911, tests/harness/README.md.
