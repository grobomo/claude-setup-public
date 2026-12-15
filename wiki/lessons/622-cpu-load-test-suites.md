# Lesson: parallel test suites, not one loop, saturate the CPUs (#622)

RCA. The cpu-load check (15-min load over 2 per CPU) failed for 2 h with no owner. Samples (ps every 2 s for 2 min, /proc/stat `processes` delta): about 95 process starts per second on 2 CPUs; time spent in `gh`, `ps`, `python3`, `bash`, `curl` calls. A 0.2 s sample of what was running showed the same few parents: a worker's `test_serve_comms_app.sh` (about 1750 lines, thousands of curl and python starts), `run-local-tests`, and the router. There was no single polling loop to slow down. Load average counts every runnable task, and a suite that forks all the time keeps the run queue at 2-3 per suite. Two or three suites at once is 4+ load on 2 CPUs.

Fix: `tools/run-local-tests` now runs at nice 10 (so claude sessions and the router win the CPU) and takes one machine-wide flock (one runner at a time; waits up to 30 min, then runs anyway).

**Lesson:** nice does not lower the load average, it only decides who is starved. To lower load, lower how many things run at once (a lock or a gate). Do both for batch work that forks a lot. When a check has no owner, name one: the card's PR owner is the worker that made the change, the manager picks it up if none.

Check: `tools/run-mutation tools/run-local-tests 'take_lock()  # held' 'pass  # held' -- bash tests/test_run_local_tests.sh` fails T17 and T18.
