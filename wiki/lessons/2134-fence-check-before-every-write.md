# Lesson: a role check that refuses writes must also cover the writes the hub makes on its own, or a fenced hub fails its reads (#2134)
Topics: testing

The store refused every write on a fenced hub, but each call first runs the lazy lease sweep (rule 4), which is a write. So once a lease had expired, every call on a fenced hub, reads included, would fail with stale_epoch. The fix: the sweep skips when the role is not primary. The test claims a lease, fences the hub, advances the clock and checks that a read still answers and the task stays claimed.

Also: the store's refusal (FencedError) fell through to the generic 500 handler. Map a known domain exception to its contract code at the one place answers are built, not in each route.
