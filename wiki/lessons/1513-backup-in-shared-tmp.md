# Lesson: a mutation backup must go in a fresh mktemp dir, never a fixed /tmp name (#1513)
Topics: testing

A fixed /tmp/x.bak can be a stale file owned by someone else: the cp failed silently and the later restore copied old content over my edit. Use `D=$(mktemp -d)` and check `git diff --stat` after restoring.
