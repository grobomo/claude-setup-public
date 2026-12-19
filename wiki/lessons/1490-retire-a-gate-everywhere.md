# Lesson: when a label stops gating, grep every check of it, not just the router's main path (#1490)
Topics: workers testing

Decision 0087 dropped worker-ok in routing, but p0_pending still required it, so a P0 whose cards had no label waited forever. Tests that used "no label" to mean "not ready" encoded the old rule and failed once it changed: rewrite them to the new meaning (manager or blocked = not startable) rather than patching the code back. Mutation check: restore the old label test and the two new tests fail.
