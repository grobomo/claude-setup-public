# Lesson: test "nothing lives too long" with a fake-clock day and a process that never ends (#1848)
Topics: testing
A run cap is only proven if the test checks both the run (it ended inside the cap) and the gaps (no process between runs). The scenario plays 48 ticks of 30 min on the fake clock; the mutation swaps the fake claude for one that blocks (the Stop-hook loop stand-in), so the "run ended" check fails. The live twin, tools/check-no-long-claude, reads only `ps -eo pid,etimes,comm` and prints pid and age, never args or env.
Check: `tests/harness/run-scenario no-long-claude` passes; `tools/run-mutation` with the block step prints CAUGHT.
