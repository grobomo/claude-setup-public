# review-agent: briefs for PRs that wait on the manager

Status: cards A (#1183, inbox, timer) and B (#1184, the agent) built. Ships in DRY RUN: it runs the agent and logs the draft, but queues nothing until `review-agent/briefing-on` exists. Plan: [review-queue-agent](../../wiki/plans/review-queue-agent.md) (#1175).

When a worker PR needs the manager (needs-main-review, protected path, auto-review refused), a read-only Sonnet agent writes a brief: what changed, risky lines, what the tests prove, a draft verdict. The manager decides; the agent never writes to GitHub.

This folder is protected (CODEOWNERS and the auto-review guard): a PR that changes the reviewer goes to the manager.

## How it works (card A)

- The router (`tools/route-merge-green-prs`) appends `{pr, head, why, ci, at}` to `~/.local/state/claude-setup/review-agent/inbox.jsonl` once per (PR, head) when the gate says needs-main-review or protected path, or the auto-review is refused.
- `brief-manager-pr` (clock user job, every 15 min) reads new lines and logs "would brief". Gates: STOP-ALL, a lock, `tools/usage-pace` not ok, 10 a day. Handled lines go to `done.jsonl`.
- Hold: only when `review-agent/briefing-on` exists (card B creates it when live), the sweep holds its refused alert 30 min; a marker `review-agent/briefed/pr-N-HEAD12` means the brief went out and replaces the alert.

## How it works (card B)

1. Read-only checkout: `git worktree add --detach` of the PR head in a temp dir; every symlink and the `.git` file deleted; removed after the run, also on failure.
2. `claude -p` in an EMPTY cwd (a `CLAUDE.md` in the PR never loads), the checkout only via `--add-dir`, tools Read/Grep/Glob, deny rules for `~` and `/etc`, no MCP, no settings, `--max-budget-usd 1`. `--max-turns` is not in `claude --help` here, so only the budget caps a run.
3. Input: rubric and CODEOWNERS from the LIVE tree, card/PR text, diff (80000 chars; cut = verdict forced to unsure, unread files listed), commits, CI, why queued. Fenced as data.
4. Output JSON validated (ASCII, no @, no foreign URL, no secret or home-path shape, caps). Bad: one retry, then a "no brief" item.
5. Live only: secretary item kind `brief` (text built here from validated fields, `fw.scan` flag -> "SUSPECT", free text dropped) and marker `briefed/pr-N-HEAD12` (holds the item id; a new head closes the old item).
6. Red CI: flake line from `tools/find-ci-flake`.
7. Learning: each run polls briefed heads and appends `{pr, head, draft, final, reason, minutes}` to `verdicts.jsonl` (#4041). `final` is the manager's verdict: `ok` (tools/approve-pr wrote `pr-N-HEAD12.ok` for this head), `changes` (a send-back posted after the head was queued: a "<!-- manager: changes -->" line or a "[claude] Review: changes", "[L4 claude] Review: changes" or "[auto-review] changes" start, comment or review, same forms as tools/route-prs), `close` (closed unmerged; rows before #4041 say `closed`), `merged` (merged with neither), `superseded` (the head moved with no verdict). `minutes` since the inbox line is the baseline. Overruled drafts (last 10, scrubbed) go into the next prompt as data.

## Hub shadow (#3073)

- With `tools/cutover get review` at `shadow`, each ok or changes draft is posted to the hub: POST /verdicts on `HUB_SOCKET`, verdict approve (ok) or reject (changes), reason "review-agent draft", Idempotency-Key `verdict-PR-HEAD`. unsure and no-brief post nothing. Any other switch word: no post.
- The socket is `HUB_SOCKET`, else the default hub socket. A hub error (also a missing socket) writes one stderr line; the brief and the loop go on.
- Under shadow a PR merged or closed less than 60 min ago is still drafted, but posts no brief item. Older ones are marked done as before.
- Why: [decision 0224](../../wiki/decisions/0224-review-shadow-verdicts.md).

Each head the daily cap leaves undrafted gets one line `{"pr": N, "head": SHA, "at": EPOCH}` in the cap log capped.jsonl.

## Going live (after one dry-run day)

1. Read the dry-run log: `journalctl --user -u cleanups`.
2. Check `verdicts.jsonl` for the baseline minutes.
3. `touch ~/.local/state/claude-setup/review-agent/briefing-on`.

## Files

- `brief-manager-pr`: the agent script (run by the fast-lane launcher `modules/clock/user-jobs-fast.d/brief-manager-pr` (every 5 min, a transient unit under flock, #4073); dry run until `briefing-on` exists).
- Master log (#2971): the script writes `review-agent.briefed` (level 1) per posted brief and `review-agent.failed` (level 2) per failure, subject = PR number, via `tools/master-log`; best effort. Test: `tests/test_review_agent_master_log.sh`.
- `approve-ok-draft` (#4223, stage 2): approves a PR whose newest draft is ok through `tools/approve-pr N --head DRAFTHEAD`, only when CI is green at that head, no protected path (tier S or P) is in the diff, the diff is at most 400 lines (`MAX_DIFF_LINES`), `STOP-ALL` is absent, the head did not move, and the learning gate passed (50 final rows in verdicts.jsonl, no ok draft overruled). Each skip logs one line. Not wired into a clock job yet. Test: `tests/test_approve_ok_draft.sh`.
- `tests/`: the test, `tests/test_brief_manager_pr.sh`.
- `README.md`: this page.

## First steps

Nothing to install: the clock user job runs it (cleanups.timer, every 15 min). Check: `journalctl --user -u cleanups` shows the runs.

Tests: `bash modules/review-agent/tests/test_brief_manager_pr.sh`.

Pacing (decision 0247): a job others wait on (planner, routing, review, replies) runs from the 1-min lane or on an event, never on the slow clock lane.
