# Lesson: a fixed `journalctl -n N` window loses the failed run once a newer run prints more than N lines, so test with a fake that honours -n (#3455)
Topics: deploy-and-services testing

The planner feed read a unit's log with `-n 50`. A unit that failed and then ran again printed 60 new lines, the "Failed with result" line fell out of the window, and the row showed the newer run's echo. A fake journal that ignores `-n` hides this; the new fake keeps only the last N lines. The same card found that "timed out" lines did not count as failures.
