# Pain held-out replay
<!-- Index: Pain held-out replay || layer 6 of plans/pain-outside-scorer.md (#3182) -->

- `replay_heldout.py`: replays held-out scenarios against the sensors and prints only counts. `--runner fork` (default) is a plain child; `--runner systemd-run` runs each sensor in a sandboxed transient unit (#3212).
- `pain-heldout-replay.service`: DRAFT, not installed. Root oneshot; lists the sandbox `-p` properties in comments.
- `pain-heldout-replay.timer`: DRAFT, not installed. Weekly (`Sun 03:00`, `Persistent=yes`).

## First steps

1. Test: `python3 -I tests/pain/test_replay_heldout.py`.
2. Run: `python3 -I modules/pain/heldout/replay_heldout.py SCENARIO_DIR SENSOR_DIR`.
3. Output is one line: `passed N failed M`. Exit 0 no failure, 1 any failure, 2 usage, missing dir or no `.json` scenario file (prints `no scenarios`: an empty set is not a pass, #3202).

Scenario file (JSON): `name`, `sensor` (a file name in SENSOR_DIR), `env` (strings), `expect_exit`. A bad file, a missing sensor, a wrong exit or a timeout (10 s) counts as failed.

## No-leak rule

Never print a scenario name, content or sensor output, not even on error. A worker who sees the output must not learn the held-out text. Sensor stdout and stderr go to /dev/null. Read only. Fixtures only for now; the real set and sandbox are later cards.
