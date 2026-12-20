# Lesson: a try-lock that never waits starves a worker when the holder is short (#1660)
Topics: workers shell-and-scripts

A non-blocking lock (wait 0) is right when the holder may run long, but a periodic 6-8 s holder (deploy-main) caught the sweep again and again, and each loss cost a full cursor round trip. Wait a bounded time (SWEEP_LOCK_WAIT, 20 s), and remember who lost so they go first next tick.

**Lesson:** pair a bounded wait with "losers go first next time"; test with a child process that holds the real flock.
