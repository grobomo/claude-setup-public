# Lesson: "the next run repairs it" is only true if the next run calls the same step (#357)

The router started a card with `route-act now` (status line, then Agent field, then `board sync-now`). Its comment said: if this fails, the status refresh on the next tick repairs it. But the refresh (`route-act status`) only rewrote the status line; nothing ever set the Agent field again. On 2026-12-14 three worker cards sat in Now with an empty Agent, and the manager's Stop judge saw them as ownerless. Worse, a failed Agent call made `now` exit before `sync-now`, so one failed side effect also blocked the next one.

Fix: each tick compares the board's Agent with the route's worker and sets it when they differ (a failure only warns), and `now` goes on to `sync-now` when the Agent call fails. When the router hands a card back (`route-act move`) the Agent is cleared.

Check: for every "the next run fixes it" comment, name the line in the next run that redoes that exact step, and write a test that starts from the half-done state (here: running route, empty Agent) and asserts the repair call.
