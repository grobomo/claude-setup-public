# Lesson: a rebase conflict can hide a duplicate feature (#481)

PR #291 conflicted with main in two files. The conflict looked like a text clash, but #476 had landed on main with its own watchdog age check in `wake-idle-claude.sh` and session facts. Git merged `wake-idle-claude.sh` without a conflict, so a "keep both sides" fix would have shipped two alarms for one event (one log line per 30 min, plus my log line and secretary item per 6 h).

Fix: after resolving, grep the merged file for the feature's key names (here `watchdog.json`), not only the conflict markers. Keep one implementation, delete the other, and move or drop its tests (say so in the PR).

Check: `grep -n watchdog.json FILE` shows one block; a mutation that adds a second alarm line makes the test fail.
