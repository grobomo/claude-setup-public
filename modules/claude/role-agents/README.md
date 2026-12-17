# claude/role-agents

Role agents with memory (#978). Plan: wiki/plans/role-agents.md (PR 739, not on main yet)

Status: phase 2, the runner skeleton (#984). No memory files yet (phase 3), no board filing yet (phase 5).

## Runner

```
python3 -I run-role-agent.py \
  NAME [--input FILE] [--dry-run]
```

- The prompt is `roles/NAME.md` plus the input text (stdin, or FILE), sent on stdin.
- One headless call, copied from the daily reflection: `systemd-run --user --scope` with a memory cap, `claude -p --restricted`, model sonnet, tools `Read,Grep,Glob` only, `--disallowedTools mcp__*`, `--strict-mcp-config`, `--permission-mode dontAsk`, max turns and max budget, `--output-format json`.
- `--add-dir` is the repo and `STATE_DIR/roles/NAME` only (the cwd is the latter). Never board.env, `~/.config/gh` or `~/.claude`.
- Env: `CLAUDE_BIN` (tests use a fake), `SCOPE_CMD` (empty = no scope), `STATE_DIR` (default `~/.local/state/claude-setup`). Skips with exit 0 while `STATE_DIR/STOP-ALL` exists.

## Answer format and checks

The agent answers `{"cards": [{"key", "title", "body", "labels"}], "summary": "...", "journal": {...}}` (a ```json fence is accepted). Bad JSON or a wrong shape: log and exit 2. The answer is untrusted (plan decision 8), so the runner:

- cuts titles to 100 chars and bodies to 4000;
- strips `@mentions` and control characters;
- keeps only labels `role:ci`, `ci`, `flake`, `infra`;
- keeps at most 3 cards; drops a card whose title is empty.

It prints the cleaned cards as JSON. Until phase 5, `--dry-run` and a plain run do the same.

## Test

    sh tests/test_run_role_agent.sh

Uses a fake `CLAUDE_BIN`: good output, bad JSON, long title, @mention, unknown label, 5 cards to 3, flags and add-dir, STOP-ALL.
