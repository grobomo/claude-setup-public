# Lesson: log each step's duration before cutting a slow loop (#1350)

Topics: workers shell-and-scripts

A claude-wake tick took 7-10 min, but the router's log lines had no timestamps, so the split between steps was guessed from the neighbours' lines. Wrapping every step in one helper that logs `step NAME: Ns rc N` makes the slow step readable from the log alone (`grep 'wake: step'`), and keeps the exit code for the existing "failed (rc N)" lines.

- Do: measure first, with one helper, then cut the biggest step.
- Check: `grep 'wake: step' claude-work.log | tail` after a tick.
