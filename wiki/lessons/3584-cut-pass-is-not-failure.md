# Lesson: a pass that hits its own time cap is a cut, not a failure; map exit 124 before systemd sees it (#3584)
Topics: clock

`timeout` exits 124 when it cuts a child. A detached unit then ends with exit-code 124 and ExecStopPost logs `job.failed`, although the next wake run redoes the pass anyway. The launcher turns 124 into exit 0 plus one level 1 `job.cut` line; a rule raises it to level 2 only at 6 lines in an hour. A test router script (env override) that sleeps past a 1 s cap proves it without a real router.
