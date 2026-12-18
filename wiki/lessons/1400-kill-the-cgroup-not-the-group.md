# Lesson: stopping a process group is not stopping a run; stop its cgroup (#1400)
Topics: workers

`timeout` puts its child in a new process group, and when the parent then exits the child is reparented to the worker's `systemd --user`. A group kill (`kill -- -PGID`) misses it, so route-stop printed "stopped" while four load burners kept hosts "host-busy" (#1383). A pid-based tree walk misses it too, since the parent is gone. The cgroup is the one thing a reparented child keeps: route-start already runs each route in a `systemd-run --user --scope`, so route-stop now also stops every pid in the leader's scope and, for old runs, the worker's processes under a systemd that started after the leader.

Check: `bash tests/test_route_stop_orphans.sh`.
