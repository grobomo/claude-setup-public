# Lesson: when a long job folds into a short lane, cap it inside the job and read its env file, never source it (#2609)
Topics: clock systemd

claude-route-now's old unit had a 980 s timeout and an `EnvironmentFile=` (claude-wake.env). The clock fast lane has a 5 min budget for all its jobs (`tests/clock/test_user_jobs_budget.py`), and a clock job gets no `EnvironmentFile=`. So the job wraps the pass in `timeout` below its manifest timeout (a pass cut short is redone by the next wake run; the router's flock stops overlap) and loads the env file as plain KEY=VALUE lines. Sourcing it would run any `$(...)` in a value as the claude user; systemd never does that (man systemd.exec, EnvironmentFile=). The test plants such a value and checks nothing ran.
