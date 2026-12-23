# Lesson: a best-effort side write goes in its own helper that swallows every error (#2276)
Topics: shell-and-scripts

Adding a hub note to tools/doing must never change its exit code. Put the call in one small script whose main wraps everything in try/except and exits 0 with one warning line, and test it with a dead socket. Mutation: make the except not match; the dead-socket case fails.
