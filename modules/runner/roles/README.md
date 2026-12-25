<!-- Index: runner/roles README || the five role JSON files and how to add a role (#2456) -->
# Runner roles

One JSON file per role: the limits and `claude -p` flags the runner uses for a task of that role (#1771). Numbers listed under `unmeasured` are guesses until the Phase 0 spike measures them.

Caps checked by the spike (#2717, [claude-p-run-caps](../../../wiki/howto/claude-p-run-caps.md)): `time_limit_s` is enforced (run-task wraps `claude -p` in `timeout`, exit 124), so it is no longer listed as unmeasured; the numbers stay as they are (the spike proved the cap works, not a better number). `max_budget_usd` is enforced too (logged-in spike: `Error: Exceeded USD budget (0.0001)`), so it is also not listed as unmeasured; its numbers stay. `memory_max` and `tasks_max` were not measured. `--max-turns` works too, but no turn counts are measured, so roles carry no `max_turns` number. Test: tests/runner/test_roles_caps_match_spike.py. Plan: [wiki/plans/rebuild-phase-4.md](../../../wiki/plans/rebuild-phase-4.md).

- `builder.json`: writes code (Bash, Read, Edit, Write, Grep, Glob); 2G memory, 1 h limit.
- `planner.json`: reads cards and the wiki, files cards, no code edits (#1808).
- `reporter.json`: report runs; code-only reports need no model (#1806).
- `reviewer.json`: read-only; writes a verdict to the hub, never to GitHub (#1807).
- `secretary.json`: light helper role; 1G memory, 15 min limit.

Every role's `settings` registers `modules/hooks/failure-counter.py` as its one `PostToolUseFailure` hook, so a 2nd identical tool failure raises pain (#3018). The path uses `$CLAUDE_PROJECT_DIR` (the dir the session started in, code.claude.com/docs/en/hooks), so a run must start in a clone of this repo; elsewhere the hook fails non-blocking. Test: tests/runner/test_roles_register_failure_counter.py.

## Add a role

1. Copy the closest file: `cp builder.json NAME.json`.
2. Set `"role"` to NAME, edit the limits and the `diet` tool list. Keep a `note` saying why.
3. Check it parses:

```
python3 -m json.tool NAME.json
```

4. Run `python3 -I tests/runner/test_dispatch.py` from the repo root. It works if it prints no failure.
5. Add the file to the list above.

## Limit tools with --tools, never --allowedTools (#2783)

`run-task` passes the diet tools as `--tools`, which limits what exists. `--allowedTools` only pre-approves: in the #2760 spike the model ran Bash though only Read and Write were pre-approved (wiki/howto/claude-p-handoff-live-spike.md, line 47). `tests/runner/test_run_task_tools_flag.py` fails if a role's argv has no single exact `--tools` or has `--allowedTools`.
