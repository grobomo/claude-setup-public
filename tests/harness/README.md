# tests/harness: scenario harness skeleton (#1755, part of #1728)
<!-- Index: Test harness skeleton (fake clock, gh, claude) || tests/harness, plan rebuild-phase-1 -->

Plan: wiki/plans/rebuild-phase-1.md, section "Harness". Run `tests/harness/run-scenario NAME`: it starts the hub stub on a temp Unix socket with the fake clock file, puts fake `gh` and `claude` first on PATH, plays `scenarios/NAME/steps`, checks `expect.json`. Exit 0 pass, 1 fail, 77 skip (no stub on this checkout).

- `clock.sh`: `clock_advance 15m` is the only way time moves. No scenario uses sleep.
- `fake-gh`: serves `gh.json` answers, logs each call, refuses every write unless listed in `gh-writes-allowed`.
- `fake-claude`: plays a JSON script as `claude -p` would (exit codes and JSON as in wiki/reports/rebuild-spike-1728.md).
- `--container`: same run in podman (image `Containerfile`, base pinned by digest, repo mounted read-only, no network, 256 MB). Opt-in; not proven by CI yet.
- Mutation: `HARNESS_FREEZE_CLOCK=1` makes `advance` do nothing, so a lease never expires and `lease-expires` must fail. `HUB_STUB=PATH` runs a different stub (for a mutated copy).
- Assumed stub interface (adjust with #1754): `python3 STUB --socket PATH`, env `HUB_CLOCK_FILE`, routes from the plan; scenario field names (`state`, `lease.expired`) follow the plan.
- `run-all-scenarios [--only GLOB] [--target T] [--container]` (#1849): runs every scenario, prints `PASS|FAIL|SKIP NAME Ns` per scenario and a count line, exits 1 if any is red. `HARNESS_SCENARIOS_DIR` and `HARNESS_RUN_SCENARIO` redirect it (for its test).
- `fake-hosted-check` and `scenarios/vps-both-down` (#1843, plan rebuild-phase-7 X4): the fake is a local HTTP server on the fake clock that raises one alert per channel (names from the scenario's `setup.json`) when no heartbeat arrives within the grace, and one recovered note on the next ping. The scenario drives the real `modules/deadman/third-watcher-ping`: no alert while either host pings, one alert 71 min after both stop. `bash tests/test_vps_both_down.sh` runs it plus 4 mutations. Proven host-direct; podman is not installed here.
