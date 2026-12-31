# Break-glass: manager pipeline actions (#1597)
<!-- Index: Break-glass: manager pipeline actions (#1597) || hook refuses hand-merge, approve, gh pr merge, board add worker-ok -->

The manager session has a PreToolUse hook (`modules/claude/continuous-work/deny-pipeline-actions.py`, plan step B6 of #1420) that refuses the pipeline's own jobs:

- `tools/hand-merge-pr`
- `gh pr merge` and the REST merge `gh api .../pulls/N/merge`
- `tools/board add ... --label worker-ok`
- a speaker switch (#4359): setting `SECRETARY_SPEAKER` (any value, also via `env` or `export`) or `tools/secretary say`/`done` with `--as router` or `--as service`. It would skip the chat-item and word checks meant for the manager's own replies (#4298), so post as the manager. Break-glass does not open it. Tools that set the variable inside (route-merge-green-prs) run outside the hook. Test: `tests/test_deny_speaker_switch.sh`.

Wrappers do not hide them: `tools/keep-output`, `timeout`, `env`, `nice`, `xargs`, `sudo -u X` are skipped when the hook looks for the command (#1751).

`tools/approve-pr N REASON` is NOT denied (#1751): it is how the manager gives the OK a tier S or manager-branch PR needs, and it never merges. A reason is required and `--over-changes` stays denied. Each allowed call is logged to `STATE_DIR/approve-pr.log`.

The router and the merge sweep do the rest; they run outside the hook. Workers never install the hook, so they are not affected.

## Use it when a person decided the pipeline must be bypassed

1. Write the flag file `~/.local/state/claude-setup/break-glass-pipeline` (STATE_DIR) with two lines:

   ```
   reason: WHY (card number)
   expires: 2026-01-01T12:00:00Z
   ```

   `expires` is an ISO 8601 time with a zone, or epoch seconds, at most 4 hours ahead.
2. Run the command. While now is before `expires`, it runs.
3. Delete the file when done. An expired flag blocks again by itself.

## What is checked and logged

- No reason, no readable expiry, a time without zone, an expiry over 4 h ahead, or a missing file all count as no flag: the command is denied.
- Every allowed use appends a line to `STATE_DIR/break-glass.log`: time, action, reason, expiry, the command (200 chars). If the log cannot be written the command is denied.
- Quoted text and heredoc bodies are data: `echo "gh pr merge"` is not an action.

Test: `modules/claude/continuous-work/tests/test_deny_pipeline_actions.sh`.
