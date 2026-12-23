# Lesson: tools/run-mutation copies the whole tree, so inside a test it costs more than the test (#2475)
Topics: testing shell-and-scripts

In tests/test_clock_tick.sh the mutation step took about 10.6 s of CPU (user+sys) of the suite's 14.1 s: run-mutation copies every tracked file (about 4800) one by one to a temp tree, while the scenario reads only four directories. The test now mutates a small copy of modules/clock, hub, runner and tests/harness itself, and the suite costs about 6 s. Same check: the mutated line must be found exactly once, and the scenario must fail. Any test that runs run-mutation as one step can do the same.

Check: `time bash tests/test_clock_tick.sh` (user+sys), and `tools/run-mutation modules/clock/tick.py OLD NEW -- bash tests/test_clock_tick.sh` still prints CAUGHT.
