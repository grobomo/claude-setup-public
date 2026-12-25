# Lesson: a fast-lane clock job only launches long work in a transient unit (#3053)
Topics: clock

Run the slow pass under `systemd-run --user --unit=NAME --collect` and have the job check `systemctl --user is-active` first: a busy unit gives "skipped, still running", exit 0. The lane budget then depends on the 10 s launcher, not the pass. Gotcha: the unit does not inherit env, so pass it with `--setenv`.
