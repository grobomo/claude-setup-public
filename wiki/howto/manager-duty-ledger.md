# The manager duty ledger (#1134)
<!-- Index: The manager duty ledger: count hand duties, weekly view (#1134) -->

Part of #742 (plan `plans/manager-duties.md`, card G). It counts how often the manager still does a duty by hand, so the list of duties can be shrunk with data.

## What it records

`tools/duty-ledger record TOOL [REF]` appends one JSON line to `~/.local/state/claude-setup/manager-duties.jsonl`: `t` (epoch), `time` (UTC), `tool`, `duty` (1..14, the plan's list), `ref` (issue or PR number). Nothing else: no GitHub or board write.

| Tool | Default duty | When the row is written |
|---|---|---|
| `approve-pr` | 1 | after the approval file is written |
| `hand-merge-pr` | 2 | after the merge succeeded |
| `secretary done` / `say` | 3 | when the command is accepted (even if it then fails) |
| `board add` | 4 | when the command is accepted |
| `board move` | 14 | when the command is accepted |
| `route-act` | 14 | at the start of any action |

Set `MANAGER_DUTY=N` (1..14) in the environment of one call to count it under another duty, for example `MANAGER_DUTY=6 tools/board move N Verify` after a live check. Without it the default above is used.

## When a call does not count

- The login (env `CLAUDE_AGENT`, else the user name) is a worker account `claude2`..`claude9`.
- No `CLAUDECODE` env: the call came from a timer or script (the router), not a manager session by hand.
- `MANAGER_DUTY_NESTED` is set: a counted tool called another counted tool. Each of the six tools sets it for its children, so `approve-pr` (which calls `secretary say`) is one row.

## The weekly view

`tools/audit-manager-role` prints, after its result line, the last 7 days: total, the top 3 duties, and the change against the 7 days before. Nothing is printed when the ledger has no rows in those 14 days. The section never changes the exit code. Chat-only decisions leave no trace; the decision-record count covers them (plan).

## Tests

`bash tests/test_duty_ledger.sh` (rules, report, each caller); `tests/test_hand_merge_pr.sh`, `tests/test_audit_manager_role.sh`.
