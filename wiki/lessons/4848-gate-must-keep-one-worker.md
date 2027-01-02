# Lesson: a load gate must never block the last idle worker when the load is not its own (#4848)
Topics: workers

Holding back a worker only lowers load if workers cause it. Sample first (vmstat, PSI, ps): here background pollers saturated 2 CPUs, so the gate idled every worker and lowered nothing. Give a gate a floor of one.
