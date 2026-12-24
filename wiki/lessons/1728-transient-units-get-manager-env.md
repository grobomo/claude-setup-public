# Lesson: a transient unit gets the user manager's environment, not the caller's, so a fake systemd-run must check the same rules systemd checks (#2713)
Topics: systemd clock testing

The planner-run, ci-health and run-health-checks clock jobs start transient units with `systemd-run --user`. Two bugs passed every test:
- PATH: the jobs exported `PATH=$HOME/.local/bin:...`, but a transient unit runs with the user manager's environment, so `gh` was not found and the planner worked on a stale card cache. Fix: `--setenv=PATH`; with no value systemd-run copies the caller's value (systemd-run(1), "-E NAME[=VALUE]").
- Working dir: `r=$here/../..` gave `--working-directory=.../clock/user-jobs.d/../../claude/role-agents`. systemd refuses it ("WorkingDirectory= expects a normalized path or '~'", seen on this host), so ci-health-run had not started since commit c59415ff0. Fix: `r=$(cd "$here/../.." && pwd)`.

Why the tests missed both: each test's stub systemd-run did `cd "$dir"` (bash accepts `..`) and `exec "$@"` with the caller's environment. The stub was more forgiving than systemd. Now one shared fake, tests/lib/fake-systemd-run, refuses an unnormalized working dir and runs the command with only HOME and a bare PATH plus the --setenv values. tests/test_clock_jobs_transient_units.sh scans every job for both rules.

Check: a fake of a system tool must fail where the tool fails. List the tool's refusals (man page plus one real try) and copy each into the fake; a fake that only records arguments proves nothing about them.
