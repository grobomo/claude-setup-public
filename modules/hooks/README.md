<!-- Index: modules/hooks README || what each hook file does, how to test it (#2369) -->
# Hooks

One Claude Code hook dispatcher for every role, plus two PostToolUse hooks for runner sessions. Not wired into any live settings yet (Phase 5). Plan context: [wiki/reports/rebuild-spike-1728.md](../../wiki/reports/rebuild-spike-1728.md).

## Files

- `dispatch.py`: the hook for every role. Reads the hook JSON on stdin and `CLAUDE_ROLE`, looks the role up in `policy.json` and answers allow (exit 0), deny (exit 2), context or count. Called by Claude Code as a hook command (not wired yet).
- `policy.json`: the role table: one list of rows per role, plus `onFailure` (default block). `HOOK_POLICY` points `dispatch.py` at another file.
- `shadow.py`: shadow mode (`HOOK_MODE=shadow`): `dispatch.py` logs "would deny" and allows. Imported by `dispatch.py`.
- `bell.py`: PostToolUse hook in a runner session: tells the model about a new bell file the runner heartbeat wrote.
- `context-size.py`: PostToolUse hook in a runner session: logs the context size, warns once near 55000 tokens (`CONTEXT_WARN`) so the model writes its handoff, and stops the run for a handoff at 70000 (`CONTEXT_LIMIT`).
- `failure-counter.py`: PostToolUseFailure hook: counts identical tool failures (tool name + first error line) per session in a state file; the 2nd calls `tools/pain-raise` once (kind `tool_failure_repeat`, source = `CLAUDE_ROLE`, the error line as evidence), a 3rd adds no call. Interrupts are skipped; always exits 0. A role's settings register it under `hooks.PostToolUseFailure` with the command `python3 -I "$CLAUDE_PROJECT_DIR/modules/hooks/failure-counter.py"`; all five runner role files now wire it (modules/runner/roles, #3018). `FAILURE_COUNTER_DIR` sets the state dir.
- `lib/__init__.py`: makes `lib` a package. Empty.
- `lib/policy.py`: pure decision code for `dispatch.py`: loads a table, matches rows, holds the safe default for unknown roles.
- `lib/splitter.py`: command splitter for `lib/policy.py`, loaded from the old hook in modules/claude/continuous-work.
- `lib/README.md`: what each file in `lib/` does and how it is tested.

## First time

Nothing to install: Python 3 standard library only. Each script has its usage in its top docstring. Try one decision by hand:

    H=modules/hooks
    E=hook_event_name
    J='{"'$E'":"PreToolUse"}'
    P="python3 -I $H/dispatch.py"
    echo "$J" | $P
    echo "exit $?"

## Tests

    T=tests/hooks
    python3 -I $T/test_dispatch.py
    python3 -I $T/test_policy.py
    python3 -I $T/test_replay.py
    python3 -I $T/test_failure_counter.py
    python3 -I $T/test_policy_events_match_spike.py
    bash tests/test_hooks_bell.sh
    bash tests/test_readmes_name_their_parts.sh

`tools/run-local-tests` runs them when a file here changes. `tests/test_readmes_name_their_parts.sh` fails if a file git tracks here is not named above.

## First steps

Nothing to install. Run the policy test first:

```
python3 -I tests/hooks/test_policy.py
```

Expected: the tests end with "OK". Then
try the hand example under First time.

## Events under claude -p (#2723)

The spike (wiki/howto/claude-p-hooks-spike.md, Claude Code 2.1.332) shows SessionStart, UserPromptSubmit, PreToolUse, PostToolUse and Stop all fire under `claude -p`. Every policy row uses PreToolUse, so each deny rule fires in headless runs. The dispatcher needs no new row: any other event falls to the safe default "count" (log only). An event the howto does not list as fired (for example SubagentStop, Notification, PreCompact) is unverified: no deny rule may rely on it. `tests/hooks/test_policy_events_match_spike.py` fails if a row does. Rerun the spike after a Claude Code update.
