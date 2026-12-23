# review-agent: briefs for PRs that wait on the manager

Status: cards A (#1183, inbox, timer) and B (#1184, the agent) built. Ships in DRY RUN: it runs the agent and logs the draft, but queues nothing until `review-agent/briefing-on` exists. Plan: [review-queue-agent](../../wiki/plans/review-queue-agent.md) (#1175).

When a worker PR needs the manager (needs-main-review, protected path, auto-review refused), a read-only Sonnet agent writes a brief: what changed, risky lines, what the tests prove, a draft verdict. The manager decides; the agent never writes to GitHub.

This folder is protected (CODEOWNERS and the auto-review guard): a PR that changes the reviewer goes to the manager.

## How it works (card A)

- The router (`tools/route-merge-green-prs`) appends `{pr, head, why, ci, at}` to `~/.local/state/claude-setup/review-agent/inbox.jsonl` once per (PR, head) when the gate says needs-main-review or protected path, or the auto-review is refused.
- `brief-manager-pr` (timer every 5 min) reads new lines and logs "would brief". Gates: STOP-ALL, a lock, `tools/usage-pace` not ok, 10 a day. Handled lines go to `done.jsonl`.
- Hold: only when `review-agent/briefing-on` exists (card B creates it when live), the sweep holds its refused alert 30 min; a marker `review-agent/briefed/pr-N-HEAD12` means the brief went out and replaces the alert.

## How it works (card B)

1. Read-only checkout: `git worktree add --detach` of the PR head in a temp dir; every symlink and the `.git` file deleted; removed after the run, also on failure.
2. `claude -p` in an EMPTY cwd (a `CLAUDE.md` in the PR never loads), the checkout only via `--add-dir`, tools Read/Grep/Glob, deny rules for `~` and `/etc`, no MCP, no settings, `--max-budget-usd 1`. `--max-turns` is not in `claude --help` here, so only the budget caps a run.
3. Input: rubric and CODEOWNERS from the LIVE tree, card/PR text, diff (80000 chars; cut = verdict forced to unsure, unread files listed), commits, CI, why queued. Fenced as data.
4. Output JSON validated (ASCII, no @, no foreign URL, no secret or home-path shape, caps). Bad: one retry, then a "no brief" item.
5. Live only: secretary item kind `brief` (text built here from validated fields, `fw.scan` flag -> "SUSPECT", free text dropped) and marker `briefed/pr-N-HEAD12` (holds the item id; a new head closes the old item).
6. Red CI: flake line from `tools/find-ci-flake`.
7. Learning: each run polls briefed heads (`.ok` file, a PR comment starting "[auto-review] changes", merged/closed) and appends `{pr, head, draft, final, reason, minutes}` to `verdicts.jsonl`. `minutes` since the inbox line is the baseline. Overruled drafts (last 10, scrubbed) go into the next prompt as data.

## Going live (after one dry-run day)

1. Read the dry-run log: `journalctl --user -u brief-manager-pr`.
2. Check `verdicts.jsonl` for the baseline minutes.
3. `touch ~/.local/state/claude-setup/review-agent/briefing-on`.

## Files

- `brief-manager-pr`: the agent script (run by the timer; dry run until `briefing-on` exists).
- `brief-manager-pr.service`: systemd user unit that runs it once.
- `brief-manager-pr.timer`: runs the service every 5 min.
- `tests/`: the test, `tests/test_brief_manager_pr.sh`.
- `README.md`: this page.

## First steps

1. `cp modules/review-agent/brief-manager-pr.{service,timer} ~/.config/systemd/user/`
2. `systemctl --user daemon-reload`
3. `systemctl --user enable --now brief-manager-pr.timer`
4. Check: `journalctl --user -u brief-manager-pr` shows runs.

Tests: `bash modules/review-agent/tests/test_brief_manager_pr.sh`.
