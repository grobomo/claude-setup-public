# Lesson: to log an event exactly once from a shell script that may run twice at once, rename the state file away first and log only if the rename won (#1714)
Topics: shell-and-scripts testing

tools/manager-off must log each flag span once, but any call (even `--status`) may find the flag expired. Two calls racing would both see it and both log. `mv FLAG FLAG.closing.$$` is atomic on one filesystem: only one caller succeeds, and only that caller appends the line. The line goes out in one `printf ... >>` so the append is a single write.

Also: when the event happened in the past (a flag found expired later), log its real end, not "now", or the history claims coverage that never existed.
