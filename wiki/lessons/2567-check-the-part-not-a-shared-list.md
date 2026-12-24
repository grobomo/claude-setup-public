# Lesson: let each part describe itself, so parallel PRs do not all edit one shared list (#2567)
Topics: testing wiki-and-docs

A README bullet per clock user job meant every job PR edited the same lines of `modules/clock/user-jobs.d/README.md`, so fold PRs conflicted. The test now checks each job's own line 2 (`# Clock user job (#N): ...`) instead; `jobs.py --list-jobs` gives the list on demand.

Gotcha: `tools/run-mutation` copies the tree with a git index but no objects, so a test that does `git clone` of `$here` gets an empty checkout. Build a tiny fixture repo (`git init` + `git add`) and filter the test to it (`ONLY=README`) instead.
