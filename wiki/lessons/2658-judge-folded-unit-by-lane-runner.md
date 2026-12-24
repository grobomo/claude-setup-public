# Lesson: a unit retired into a clock lane must be judged by the lane's timer, not by its lane's name (#2658)
Topics: monitoring testing

A retired-units.d line names where a job went: sometimes a unit (cleanups.timer), sometimes a place (clock, health-checks, checks.conf). tools/write-qa-notes asked systemd about "clock", which is no unit, so every unit folded into the clock lanes looked "not installed". The fix maps a place to its runner: the job file's lane (user-jobs.d and user-jobs-fast.d -> cleanups.timer, jobs.d -> clock.timer); health-checks and checks.conf go through the clock job run-health-checks. A job in no lane is a finding that names it.

Rule: when a data file mixes two kinds of value (a unit name or a place), resolve the place to a real thing before asking a system about it, and test both kinds. A test that fakes the wrong name (a unit called clock) passes and proves nothing.
