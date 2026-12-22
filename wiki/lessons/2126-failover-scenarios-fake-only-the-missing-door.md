# Lesson: when a module's HTTP door is not built yet, wrap the real hub with a thin fake door instead of faking the whole hub (#2126)
Topics: testing
<!-- Index: Lesson: fake only the missing door (failover scenarios, #2126) -->

The failover scenarios need `promote` to talk to a hub that has `/fence` routes. The real hub has the fence table and the check in `Store.write` (#2069) but no such routes yet. A fake hub would have tested the fake. `tests/harness/failover.py` instead subclasses the real `Hub`: it adds `/fence`, `/fence/promote`, `/fence/demote`, the `X-Hub-Epoch` header check and `last_event_id` in `/health`, and leaves tasks, leases, events and the fence check in `Store.write` real. A mutation of `Store.write` (event stamped with epoch 0) then fails the scenario, which a full fake could not show.

Two traps found while doing it: `promote` verify needs `last_event_id` in `/health` (contract v6, not in the real hub), and a scenario that runs two promoters must use two `PROMOTE_DIR`s, since one dir takes a lock and the second run exits 1, not 4.

Check: `tests/harness/run-scenario failover-vps-dies`, then the mutation in `tests/test_failover_scenarios_b_2126.sh`.
