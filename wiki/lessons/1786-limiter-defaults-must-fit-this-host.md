# Lesson: a limiter default must be checked against the smallest host that runs the tests (#1786)
Topics: testing workers

My first RAM floor (1500 MB) made `run-scenario` wait forever on this host, which had about 500 MB of MemAvailable with other workers running. A floor is a gate on every test that now takes a slot, so a guess that is too high stops the whole local suite, not only the runner.

Check: `grep MemAvailable /proc/meminfo` before choosing a floor; the shipped default sits well under it and is marked unmeasured in slots.json.
