# Lesson: log who called before cutting calls; a counter by tool name hides the real caller (#819)

#813 made board's reads cheaper, yet board's GraphQL calls/min hardly moved (31.4 -> 28.1). The call log only said "board", and every script runs board, so it could not say which subcommand or which script was the hot one. Reading the code showed one cause the log could not: `board sync-now` (run on every task-line change) read the whole project 2-3 times per run and marked the shared cards copy stale even when it moved nothing, so the next reader fetched again.

Two reusable points:
- A rate counter keyed by tool name is not enough when one tool serves many callers. Log the subcommand and the parent program (walk /proc up past wrappers like `timeout` and `bash -c`), so the top caller is one command away.
- "Invalidate the cache on every write command" is safe but costly for a command that usually writes nothing. Invalidate when something actually changed, and detect "changed" at the one place every write passes (here `gh()`), not with a counter in the happy path: a run that dies after its first write never reaches the counter's check.

Check: `tools/gh-limit-check --by-parent 30` names a subcommand and a parent script on each row, not only "board".
