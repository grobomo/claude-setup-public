# Lesson: a claim that survives kill -9 needs no new route if the hub already has task leases: one task per object, the same idempotency key from every claimer (#1779)
Topics: testing

The pain responder needed "only one responder works on a case" and "a dead responder's case is taken over". The hub already had tasks with leases that expire on the hub clock. One task per case, created with the key `pain-case-ID` by every responder (same agent token, so the hub returns the same task), gives one claim winner; a kill -9 leaves the lease, and advancing the fake clock past its ttl lets the next responder in. The only new route was a compare-and-set on the case state, so the state stays in the hub and the loser of a race gets 409 instead of overwriting it.

Gotcha: kill -9 of a Python parent leaves its runbook child running. Start the process in its own session and kill the group, or a stray `sleep` writes into the next test's files.
