# claude/role-agents

Role agents with memory (#978). Plan: wiki/plans/role-agents.md (PR 739, not on main yet)

Status: phase 1, the CI failure watcher (#983), and phase 2, the runner skeleton (#984). No memory files yet (phase 3), no board filing yet (phase 5).

## Runner

    python3 -I run-role-agent.py NAME [--input FILE] [--dry-run]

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

Standing "employee" roles that watch one area and file a few well-argued cards. Plan: `wiki/plans/role-agents.md` (the #978 plan PR). This folder is built in phases; phase 1 is the CI failure watcher (#983).

## CI failure watcher (`watch-ci-failures.py`, no LLM)

Sees every failed CI run within about 10 minutes and queues it for a later triage run. It never calls Claude.

Each run (every 5 min by `watch-ci-failures.timer`):

1. One call: `gh api repos/REPO/actions/runs -X GET -f status=failure -f per_page=50`.
2. Run ids not in `STATE_DIR/roles/ci/seen.json` are new. For each: the failed job names (`.../runs/ID/jobs`) and a log tail (`gh run view ID --log-failed`), at most 150 lines and 20 KB.
3. One JSON line per new run is appended to `STATE_DIR/roles/ci/inbox.jsonl`: `run_id, workflow, branch, sha, event, created_at, url, failed_jobs, log_tail, triaged=false`.
4. `seen.json` keeps the newest 2000 ids.

Rules:
- First run ever (no `seen.json`): existing failures are marked seen, the inbox stays empty (no flood).
- gh or network error: one log line, exit 0, nothing written. The next run retries.
- `STATE_DIR/STOP-ALL` present: does nothing.
- A run whose log has expired still gets an entry, with `(no log: ...)` as the tail.
- Log text is untrusted data (CI logs can carry injected text); later phases never give it tool access.

Env: `CI_REPO` (OWNER/NAME; default the checkout's repo via gh, like `tools/report-ci-health`), `STATE_DIR` (default `~/.local/state/claude-setup`), `GH` (tests).

The `.service` and `.timer` here are NOT installed or enabled yet; phase 6 of #978 adds the install script. To look by hand: `CI_REPO=OWNER/NAME python3 -I watch-ci-failures.py` (writes the state files).

Test: `bash tests/test_watch_ci_failures.sh` (fake `GH`, offline).
