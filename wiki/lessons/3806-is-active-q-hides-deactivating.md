# Lesson: `systemctl is-active -q` is false for a deactivating unit, so a launcher that only checks it starts systemd-run against a stopping unit and waits; print the state and skip on deactivating too, and pass --no-block (#3806)
Topics: deploy-and-services testing

`is-active -q` returns 0 only for "active". A unit in "deactivating" (running ExecStopPost) returns non-zero, so the fast-lane launchers went on to `systemd-run --unit=SAME`, which blocks until the old unit is gone. Fix: read the printed state with `case` (active, activating, deactivating, reloading -> skip) and start the pass with `--no-block` so the launcher never waits on the job queue.

Source: systemctl(1) and systemd-run(1) man pages (is-active, --no-block).
