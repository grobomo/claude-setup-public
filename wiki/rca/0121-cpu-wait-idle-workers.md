# RCA: CPU wait: PSI cpu some avg300 51-66, 2590 gh/10 min
<!-- Index: RCA: CPU wait: PSI cpu some avg300 51-66, 2590 gh/10 min || #4541 -->

## Symptom
The host (2 CPUs) runs with tasks waiting for CPU most of the time, so workers are held back as host-busy and runs go slowly (#4160). Two read-only baseline windows of `tools/measure-cpu-load 600` on 2026-12-31 (CSV rows in wiki/plans/cpu-experiments-4160.md):

- Run 1 (03:43-03:53 host time): load1 8.1 at start, 3.1 at end; PSI cpu some avg300 66.2 -> 51.0; sys 22.5 percent.
- Top cgroup: comms-app.service 234.6 CPU-s of 1200 available (20 percent of the host, 5x the next cgroup, a worker run scope at 47.0).
- New processes (lower bound, 0.5 s scan): gh 2590, python3 1263, bash 218, timeout 202. That is about 4.3 gh starts per second.
- Run 2 (03:54-04:04): load1 2.7 at end; PSI cpu some avg300 49.8 -> 36.1; sys 16.7 percent; comms-app.service 422.0 CPU-s (35 percent of the host; next a worker scope at 91.5); gh 2421, python3 732.
- Both runs: comms-app is the top cgroup and gh the top new process. Run 2 started 11 min after run 1, not at another hour (one worker run cannot wait hours); a later card can repeat it at another hour.

## Timeline
- #4160: request to find where idle-worker CPU wait comes from.
- #4185: tools/measure-cpu-load built.
- #4508 (merged): the busy meter reads labels from the board's cards copy, gh only for a card the copy lacks.
- 2026-12-31: these baselines (#4541).

## Cause chain (5 whys)
1. Why do tasks wait for CPU? Demand is above 2 CPUs; the biggest single consumer is comms-app.service (234.6 and 422.0 s in two 600 s windows).
2. Why does comms-app use that much? It starts thousands of short child processes: sampling the parents of live gh processes for 10 s gave 71 of 73 under comms-app.service, parent python3 (command line: `measure-worker-busy --json --causes --hours 3`, 20 of 27 parent samples).
3. Why does the busy meter start gh? Live gh command lines were `gh issue view N --json labels` (37 of 44 samples): `gh_labels()` in tools/measure-worker-busy runs one gh per route-N card in the 3 h window that the cards copy lacks (#4508 fallback).
4. Why are many cards missing from the copy? Inferred, not yet checked: the copy holds board items; cards run and closed in the last 3 h may not be in it, so every refresh asks gh again, with no cache of the answer.
5. Why is it run so often? comms-app gets the worker alarm row from `tools/worker-alarm show` (serve-comms-app.py, WORKER_ALARM_CMD, #504), which reads the meter; each page or status refresh can start a new meter run. Refresh rate not measured here.

Each gh start is a Go binary plus TLS and a network wait, so the cost is CPU (exec, TLS) and also sys time (22.5 percent).

## Why tests missed it
The meter tests feed labels through MEASURE_LABELS_CMD (a test command), so no test counts how many gh calls a real run makes. No test bounds the process starts per refresh.

## Why nobody noticed sooner (missing alarm?)
No sensor watches CPU pressure per cgroup or exec rate. The router only gates on load (4 x CPUs), which does not say who causes it. Until #4185 there was no tool to name the cgroup.

## Fix
Not in this card (#4541 changes no timer, hook or router code). Ranked next step in wiki/plans/cpu-experiments-4160.md: method (a), fewer gh calls, starting with the busy meter's per-card label lookup (cache the answer per card, or one list call per refresh), as its own card.

## Prevention
- A test that runs the meter with a fake gh and fails when it is called more than once per refresh.
- A pain sensor on PSI cpu some avg300 plus the top cgroup from measure-cpu-load (uncovered for now: tests/pain/uncovered.d/0121).
