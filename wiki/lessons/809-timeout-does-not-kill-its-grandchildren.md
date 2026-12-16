# Lesson: a timed-out route leaves orphans that no group or session id finds (#809)

A route runs under `timeout -k 10 3600 claude -p`. `timeout` kills its own process group only. Tools claude started (run-local-tests, shellcheck) that outlive it are re-parented to init and keep running, holding swap full (#806).

Neither the process group nor the session id finds them: Claude Code starts every Bash tool command in a new session, so a leftover shellcheck has sid = its bash pid, not the route leader's. (First try: kill by "sid == leader pid"; it would have reaped 0 on the real case.)

What does find them is the owner. A worker user runs one route at a time, so when a route ends the router calls `route-stop --reap WORKER CARD PID`: every process owned by WORKER is killed (as WORKER), except descendants of another live route of that worker and an allow-list of comm prefixes (`systemd`, `(sd-pam)`, `dbus`, and podman's `catatonit`, `conmon`, `pasta`, `slirp4netns`, `rootlessport`: the user manager and container plumbing must survive). Orphans of a running route are #810's job (`tools/reap-worker-orphans`). The pid is only logged, so pid reuse cannot matter.

Test: model a Bash-tool child (own `setsid` session, parent gone), not just a child of the leader's session.

Check: after a route ends, `ps -u WORKER -o pid,ppid,sid,etime,cmd` shows only the user manager.
