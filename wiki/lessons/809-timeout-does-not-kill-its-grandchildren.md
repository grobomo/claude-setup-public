# Lesson: `timeout` kills the worker's process group, not its session, so a timed-out route leaves orphans (#809)

A route runs under `timeout -k 10 3600 claude -p`. `timeout` puts itself and claude in a new process group, and kills that group. Tools claude started (run-local-tests, shellcheck) that outlive it are re-parented to init and kept running, holding swap full (#806). route-stop's group kill never saw them either: the group it knows is the leader's, not timeout's.

What still ties them to the route is the session id: route-start starts the leader with setsid, and every descendant keeps that sid unless it calls setsid itself. The kernel does not reuse a pid while it is a live session id, so "sid == dead leader pid" is a safe key. The router now calls `route-stop --reap` for every ended local route.

Not covered: a descendant that calls setsid itself (a daemon). A systemd scope would catch those; `systemd-run --user` is not available in the test environment, so it is not tested here.

Check: after a route ends, `ps -u WORKER -o sid,cmd` shows no process whose sid is that route's old leader pid.
