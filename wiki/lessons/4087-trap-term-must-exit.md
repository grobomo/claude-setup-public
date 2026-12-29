# Lesson: a TERM trap that does not exit swallows the signal; the script carries on (#4087)
Topics: shell-and-scripts testing
<!-- Index: Lesson: a TERM trap must exit (#4087) || trap 'cleanup' EXIT INT TERM lets a stopped runner keep going -->

The maintenance runner set `trap 'resume_workers' EXIT INT TERM` so a stopped run would resume the workers. In bash and sh a trap on TERM replaces the default "die": the handler runs, and the script goes on with the next command. A `systemctl stop` of the runner resumed the workers and then kept waiting and ran the jobs anyway.

- Pattern: put cleanup on EXIT only, and make the signals end the script: `trap 'exit 130' INT` and `trap 'exit 143' TERM`. exit then runs the EXIT trap once.
- Check: a test starts the script in the background, sends TERM while it waits, and expects exit 143 within a few seconds and no job run (modules/system/maintenance/tests/test_maintenance_pauses_workers.sh case 5). A mutation that puts the cleanup back on TERM fails that case.
- Gotcha: a foreground `sleep` delays the trap until it ends, so keep sleeps in wait loops short (1 s here).
