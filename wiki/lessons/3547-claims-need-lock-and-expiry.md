# Lesson: a claims file needs one lock around read-pick-write and must drop expired rows (#3547)
Topics: runner
<!-- Index: Lesson 3547: claims file lock and expiry -->

- Hand-out of unique items to parallel callers: take an flock on a side file, read, pick, write via temp + os.replace, release. Without the lock two runs read the same claims and pick the same key (mutation: test 6 failed, n=3 u=2).
- Drop expired claims at rewrite time, so "no key twice in the file" holds even after a lease runs out.
