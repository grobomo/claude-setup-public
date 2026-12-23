# Lesson: a fix for a pattern bug must grep every site of the pattern, not only the one that failed (#2513)
Topics: workers deploy-and-services

#2048 moved the merge sweep's background review into its own user unit (`systemd-run --user`), because a unit with KillMode=control-group kills every process left in its cgroup when it ends, and `start_new_session=True` (setsid) does not leave the cgroup. The router had the same plain `Popen(..., start_new_session=True)` for its pre-merge review and the worker exam, so those died with the wake tick for weeks more.

- Pattern: when a fix names a cause ("setsid does not leave the cgroup"), grep for the cause (`grep -rn start_new_session tools`) and check each hit, in the same PR or as listed follow-up cards.
- Check: a hit that waits for its child (tools/board refresh) or already starts a scope (tools/route-start via as-worker) is fine; one that returns while the child runs is not.
- Test: a fake `systemd-run` on PATH that records its argv shows which path the code took (tests/test_route_review_survives.py).
