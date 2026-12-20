# Lesson: when a rule holds work, ask which held work is safe to release, not whether to hold (#1498)
Topics: workers

The P0 hold (#555) stopped every fix run, so idle p0-standby workers could not rebase PRs that only they can rebase and the merge backlog grew. A conflict rebase is short and needs no new work, so it is safe to release for a worker with no P0 card. In the router the held fix is remembered and retried where the worker would turn p0-standby, so a P0 card always wins by order, with no extra "is a P0 card startable" check.

Check: tests/test_route_p0_standby_rebase.sh (P1 fails on the old router).
