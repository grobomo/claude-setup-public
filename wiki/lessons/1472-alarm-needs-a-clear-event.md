# Lesson: an alarm that is only ever added needs a "last good run" mark to clear it (#1472)
Topics: deploy-and-services

The watchdog turned every deploy-alarm.txt line of the last 24 h into an active key, so a fetch failure at 16:41 stayed active after good deploys at 17:21 and 17:31 and held the alarm agent all day (#1178, #1180). Fix: deploy-main writes an ok stamp at the end of every clean run (one EXIT trap, so the "nothing new" early exits count too) and the watchdog ignores alarm lines at or before it.

Check: for any append-only alarm log read as "active problems", ask what event ends each problem and write that event down.
