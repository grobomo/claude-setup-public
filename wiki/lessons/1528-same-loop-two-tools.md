# Lesson: when you fix a loop in one tool, grep for its twin (#1528)
Topics: workers testing

The sweep's refresh livelock (#1523, decision 0127) was fixed there, but hand-merge-pr had the same "main moved, update, retry" loop and looped on PRs 1224 and 1244. Fix: a per-PR count in the state dir, and after 2 updates merge if the changed files are disjoint. Reuse the sweep's files_overlap instead of copying it.

**Lesson:** after fixing a retry loop, search the repo for other callers of the same command (here `update-branch`) and fix them in the same pass.
