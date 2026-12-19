# Lesson: test each alarm limit on both sides of its line, or a changed default goes unseen (#1489)
Topics: workers testing

A first run of the new flow-alarm tests passed 137 of 137 while two mutations (LOW-SUPPLY "+ 2" turned into "+ 1", LOW-BUSY default 80 turned back into 50) also passed: the fixtures sat far from the limit (3 startable cards vs 2 needed, 81% vs 80%). Each limit needs one fixture just under and one just over it (2 vs 3 cards, 79% vs 80%), and a mutation run (tools/run-mutation) is what shows the gap. Also: `worker-alarm check` now exits 1 while an alarm is due, `show` stays 0 because its callers (comms app, watchdog) read non-zero as "the tool failed".
