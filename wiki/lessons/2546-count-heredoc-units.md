# Lesson: an inventory that finds unit files by name misses units an installer writes from a heredoc, so scan the installers too (#2546)
Topics: systemd testing

tools/inventory-timers found only `*.timer` files, so the two gsu timers (written by `cat > "$UD/$N.timer" <<EOF` in modules/claude/gsu-run) were never counted or marked. Fix: also grep `*.sh` for that heredoc write and take the name from the `N=` line. Check: a fixture installer with `N=foo` shows `foo.timer UNMARKED` until it gets a row.
