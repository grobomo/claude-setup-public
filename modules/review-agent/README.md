# review-agent: briefs for PRs that wait on the manager

Status: card A built (#1183): inbox and timer, log only, no model call yet (card B). Plan: [review-queue-agent](../../wiki/plans/review-queue-agent.md) (#1175).

When a worker PR needs the manager (needs-main-review, protected path, auto-review refused), a read-only Sonnet agent writes a brief: what changed, risky lines, what the tests prove, a draft verdict. The manager decides; the agent never writes to GitHub.

This folder is protected (CODEOWNERS and the auto-review guard): a PR that changes the reviewer goes to the manager.

## How it works (card A)

- `tools/route-merge-green-prs` appends `{pr, head, why, ci, at}` to `~/.local/state/claude-setup/review-agent/inbox.jsonl` once per (PR, head) when the gate says needs-main-review or protected path, or the auto-review is refused.
- `brief-manager-pr` (timer every 5 min) reads new lines and logs "would brief". Gates: STOP-ALL, a lock, `tools/usage-pace` not ok, 10 a day. Handled lines go to `done.jsonl`.
- Hold: only when `review-agent/briefing-on` exists (card B creates it when live), the sweep holds its refused alert 30 min; a marker `review-agent/briefed/pr-N-HEAD12` means the brief went out and replaces the alert.

## First-time steps

1. `cp modules/review-agent/brief-manager-pr.{service,timer} ~/.config/systemd/user/`
2. `systemctl --user daemon-reload`
3. `systemctl --user enable --now brief-manager-pr.timer`
4. Check: `journalctl --user -u brief-manager-pr` shows runs.

Tests: `bash modules/review-agent/tests/test_brief_manager_pr.sh`.
