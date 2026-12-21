# Lesson: a runner fences itself on its own monotonic clock, and logs why before it talks to the hub (#1771)
Topics: workers testing

- A lease self-fence must not read the hub's clock: when the hub is down there is no clock to read, and a skewed hub clock would kill runs early. Count seconds since the last good heartbeat with `time.monotonic()` on the runner host.
- The first test of the hub-down case failed for a second reason: the runner printed the failure reason only after a successful journal write, and the hub was down. Write the local log line first, then try the hub; a failure path must not depend on the thing that failed.
- How to check: tests/runner/test_run_task.py `test_self_fence_when_hub_silent` kills the stub mid-run and expects "self-fence" on stderr and the claude process gone.
