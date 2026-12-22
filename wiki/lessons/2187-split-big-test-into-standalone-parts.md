# Lesson: a part of a big shell test only runs alone if its helpers and fakes are shared (#2187)
Topics: testing shell-and-scripts

Sourced test parts shared hidden state: helper functions, variables, a replaced fake command and an env export from an earlier part. A filter (ROUTE_TEST_ONLY) that skips parts then fails with "command not found" or silent wrong results.

- Run each part alone and fix every failure: move shared helpers to one sourced file (lib/route-parts/common.sh), give a part its own setup if it starts mid-scenario.
- A fake rewritten midway (the start fake) becomes a function that is called again before the parts.
- Gotcha: scripted moves of multi-line functions over-cut when a line ends in a comment. Move by exact line range, then check `git diff --stat`.
