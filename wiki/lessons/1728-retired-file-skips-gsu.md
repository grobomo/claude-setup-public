# Lesson: a retired-units.d file for a unit the installer still enables makes deploy-main disable a live unit with no gsu run (#1728)
Topics: deploy-and-services testing

#2377 added `retired-units.d/claude-work` for a timer that the cutover (modules/cutover/retire-timers.txt) retires only after the user approves a gsu run (#2148). deploy-main retires every unit listed in `retired-units.d` (decision 0195) on the next deploy, so merging it would have stopped the timer that starts the manager sessions, before any approval. The manager closed the PR.

#2382 hit the same conflict from the other side: ci-health had a retired file while the installer still enabled it. The worker dropped it from both loops, and added a test (#2706) that fails when a unit is both retired and still enabled. Its first mutation missed because it changed only the return value, not the check.

Rule: add a retired-units.d file only when the installer no longer enables that unit. A retirement that waits on approval stays out of the directory until the approval.

Check: grep the unit name in the installer; any enable hit means no retired file. Then run the retired-units tests.
