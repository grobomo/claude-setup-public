# Lesson: an alarm about "no work" must read the router's own startable list, not re-derive it (#1426)
Topics: workers testing

The NO CARDS alarm fired on every "no-cards" verdict, so a Queued column of blocked, parent or manager cards looked like a fault. The router already had `Router.routable()` (pool minus parents), unused. The fix publishes that list in the heartbeat as `startable`; tools/worker-alarm only reads it. A copy of the predicate in the alarm would drift from the router (part of #1420).

Gotcha: a new test inserted between a fixture and the check that uses it broke that check (A9). Add new checks after a block's last `chk`, not after its setup line.
