# Lesson: run start-up helpers from origin/main, not the working tree (#2647)
Topics: workers

A worker checkout can sit on an old dirty branch, so scripts run from the tree are old. Run them from `git show origin/main:PATH` on a temp copy, and park (stash -u, detach) a dirty checkout older than 1 day. Test with a fake origin and clone; the mutation is to read the tree copy.
