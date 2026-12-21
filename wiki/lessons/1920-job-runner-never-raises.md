# Lesson: a job runner must catch everything per job, including its own pain post (#1920)
Topics: clock

A loop that runs many jobs needs a try/except around each one, and the failure report itself must be best effort. Otherwise one bad job (or a hub that is down while reporting) stops all later jobs. Prove it with a mutation that narrows the except clause: the test with two jobs fails.
