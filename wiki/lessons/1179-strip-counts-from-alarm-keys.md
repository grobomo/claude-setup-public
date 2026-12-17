# Lesson: strip every changing count from an alarm key, or the streak restarts and nothing ever escalates (#1179)

An alarm key is what the watchdog counts runs by. `tools/worker-alarm` writes "LONG: #5 running 80 min" and "STUCK PR ... after 3 fix runs": the number changes each run, so the key changed, the streak restarted at 1, and the ladder (and now the alarm-agent inbox at streak 6) never fired for exactly the alarms that last longest.

- Do: keep the count in the message, take it out of the key (`norm()` in `modules/claude/office-watchdog/check-office.py`).
- Check: a test that feeds the same alarm twice with different counts and expects streak 2.
- Gotcha: a whitelist of patterns ("for N min", "running N min", "after N fix runs") misses a new count format; add a pattern and a test when worker-alarm gains a line.
