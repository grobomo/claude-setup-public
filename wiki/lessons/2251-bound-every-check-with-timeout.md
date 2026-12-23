# Lesson: give every check in a runner a time limit, and bound the test that proves it (#2251)
Topics: testing
- `timeout -k 3 N cmd` signals the whole process group, so a `sleep` child cannot hold the `$(...)` pipe open.
- Exit 124 means timed out: map it to FAIL (or SKIP for optional checks) with the word timeout.
- A mutation that removes the limit makes the test hang; wrap the test's own runs in `timeout` so the mutation fails fast.
