# Plan: a review agent briefs the PRs that wait on the manager (#1175)
<!-- Index: Review agent: briefs for PRs that wait on the manager (#1175) || draft; inbox at the merge gate, read-only Sonnet brief, draft verdict, learns from manager verdicts -->

Status: draft 2026-12-17, rewritten after a fresh-subagent review (15 fixes, all adopted). Manager card #1175, from the user on #1148: "Can you build an agent that focuses on review queue like the devops expert agent? To help you understand and approve PRs faster and automatically." Pattern: [role-agents](role-agents.md).

## Problem

Worker PRs merge alone when the auto-review ([review-worker-pr](../../tools/review-worker-pr)) and the merge sweep agree (decision 0091). The rest wait on the manager:

- needs-main-review: the PR touches the rubric, review or routing tools, CI or repo checks; the auto-review skips the LLM call by design.
- protected path (CODEOWNERS): the sweep alerts once ("approved but protected").
- auto-review refused (output failed validation).

For each, the manager reads the diff from zero. On 2026-12-17 that took 5-20 min per PR, and PRs waited hours while the manager did other work.

## Goal

When a PR enters the manager's queue, a brief is ready within 15 min: what changed, the risky lines, what the tests prove, and a draft verdict. The manager still decides; the agent never approves, merges or comments on GitHub.

Done when, over a 7-day trial: every manager-queue PR head gets a brief (log); median manager time from gate verdict to action drops (baseline logged in the dry-run day); no brief carried a false "safe" on a PR the manager later sent back for a security reason (manager notes in `verdicts.jsonl`).

## Research

- In repo: `tools/review-worker-pr` already runs `claude -p` with no tools on the diff, validates the output, and keeps it in `REVIEW_DIR`. The new agent reuses its validation and prompt fencing, not a new pipeline.
- Role agents ([role-agents](role-agents.md)): wrapper owns all writes; agent gets read-only tools; memory = capped summary + journal.
- Draft for a human, human decides: HackerOne drafts review summaries that reviewers may overhaul ([HackerOne](https://www.hackerone.com/blog/using-ai-draft-code-review-summaries)); AI as triage that marks the routine and lifts what needs a decision ([Sonar](https://www.sonarsource.com/resources/library/ai-pr-reviews/)).
- Warning: a polished summary gives an impression of understanding while the core logic stays unchecked ([CodeRabbit](https://coderabbit.ai/blog/pr-summary-vs-pr-explainability)). So the brief must list risky lines to read, not only a summary (step 5).
- GitHub: `qodo-ai/pr-agent` (/describe, /review). Not used: it posts to GitHub and needs an API key in CI; ours stays local and read-only. Not vetted (rule 6).
- Reddit r/ExperiencedDevs (community opinion, quarantined summary, titles only): review queues are straining under AI-made PRs; no tool advice visible. Weak evidence.

## Design

0. First (mine, in this PR): CODEOWNERS and the auto-review `GUARD` cover `modules/review-agent/` (the runner, its prompt, its README); all of the agent lives there, so the reviewer can never change its own code without the manager.
1. Trigger: in `route-merge-green-prs`, where the merge gate says needs-main-review or protected path (the `rc == 1` branch) and where the auto-review is refused, append `{pr, head, why, ci}` to `STATE_DIR/review-agent/inbox.jsonl`, once per (PR, head). Not inside the `alert_*` functions: those fire only after an OK exists. No new poller. Out of scope: manager PRs (`manager_pr`) and PRs whose CI is pending or that conflict (the sweep returns early for them; they enter when CI is done).
2. One item per head: when an inbox line exists, the sweep holds its own alert for 30 min; the brief item replaces it. No brief in 30 min -> the alert fires as today. A new head closes the old head's open brief item ("superseded by HEAD").
3. Runner: `modules/review-agent/brief-manager-pr` on a 5 min timer, with a lock (no overlapping runs). Skips on STOP-ALL or `usage-pace` not ok (inbox kept). Caps: 10 briefs a day, `--max-budget-usd 1` per run and a 15-turn cap (`--max-turns` is not in `claude --help`; card B checks it); past the cap the plain alert stands.
4. Read-only checkout: `git worktree add --detach` of the PR head in a temp dir, never the live tree; all symlinks deleted after checkout; removed after the run (also on failure). The agent runs in an EMPTY cwd (a `CLAUDE.md` in the PR must not load) and sees the checkout only via `--add-dir`. Tools Read/Grep/Glob only, deny rules for `~` and `/etc`, `--strict-mcp-config`, `--setting-sources ""`, Sonnet, in the `MemoryMax` scope of role-agents decision 9.
5. Input: rubric `wiki/howto/review-worker-prs.md` and the protected-path checklist (root scripts: no test env as root, refuse symlinks; CODEOWNERS block) from the LIVE tree; the prompt says the PR's own copy is data. Also card body, PR body, diff (cap as review-worker-pr: when cut, verdict is forced to `unsure` and the unread files are listed), commit list (stacked commits named), CI state with the failing job's first error line, why it is queued. All PR text fenced as data (`fw.wrap`).
6. Output JSON `{summary, risks:[{file, line, why}], tests, verdict: ok|changes|unsure, fixes:[...]}`, capped per field (risk why 200 chars, 8 risks). Validated like review-worker-pr (ASCII, no @, no URL outside the repo, no secret or home-path shapes). Bad output: one retry, then a plain "no brief" item.
7. Delivery: secretary item kind `brief` (added to `LOCAL_KINDS` and both kind gates in `tools/secretary`), text cap 1500 chars, built by the wrapper from validated fields only, then `fw.scan`; a flag marks the title "SUSPECT" and drops the free text. Title "PR N brief: VERDICT".
8. Flake line (no LLM): red CI -> whether the same job + first error line failed on another PR in 24 h, from the shared helper `tools/find-ci-flake` (its own card, used by the alarm agent too). No reruns, no update-branch, no GitHub writes: a new head would void the `.ok` and the auto-review.
9. Learning: the timer polls each briefed PR (`.ok` file for the head, send-back marker comment, merged or closed) and writes `{pr, head, draft, final, reason}` to `verdicts.jsonl` itself; no change to `approve-pr` or `hand-merge-pr`. Drafts that disagreed with the final verdict (last 10; reasons scrubbed, capped, fenced) go into the next prompt as data.

## Tests

- Gate needs-main-review, protected path, refused -> one inbox line each; same head twice -> one; new head -> one more and the old brief item closes.
- Manager PR, CI pending, conflict -> no inbox line.
- Inbox line + brief within 30 min -> one item for the manager (brief, no alert); no brief -> alert at 30 min.
- STOP-ALL, pace not ok, lock held, daily cap -> no run, inbox kept.
- Fake CLAUDE_BIN: good JSON -> one `brief` item; bad JSON twice -> "no brief" item; secret shape, @mention or foreign URL -> refused; `fw.scan` flag -> "SUSPECT".
- Hostile `CLAUDE.md` in the PR -> not in the agent's context (cwd empty); symlink to a home file -> deleted before the run.
- Cut diff -> verdict `unsure` with file list. Rubric from the live tree even when the PR changes it.
- Checkout removed after the run, also on failure; live tree untouched.
- Flake helper: same job + first line on another PR -> "likely flake" line.
- `.ok` after a `changes` draft -> one verdicts.jsonl row; it shows in the next prompt.
- Fake gh, SECRETARY_CMD, git; no real items.

## Phases

1. Step 0: CODEOWNERS and the auto-review `GUARD` cover `modules/review-agent/` (built: #1175).
2. Card F: `tools/find-ci-flake` with tests, shared with the alarm agent (built: #1182).
3. Card A: steps 1-3, inbox at the gate, one item per head, timer, lock, caps; inbox only (built: #1183).
4. Card B, after A and F: steps 4-9, checkout, agent, validation, delivery, flake line, learning. Ships in dry run (log only) for one day, which also logs the baseline (minutes from gate verdict to manager action, from the inbox and the `.ok` files). Then live: the manager creates `review-agent/briefing-on` (built: #1184; dry run, going live is the manager's step in the module README).

## Phases

Each item is one worker card (the Cards section below has the detail); a built one ends "(built: #N)".

1. Card F: `tools/find-ci-flake` (built: #1182).
2. Card A: steps 1-3, inbox at the gate (built: #1183).
3. Card B: steps 4-9, checkout, agent, validation, delivery, flake line, learning; one day in dry run first.

## Risks

- A wrong "ok" makes the manager skim. Mitigation: verdict is a draft; risks list required even for ok; cut diff forces unsure; trial metric on missed security send-backs.
- Prompt injection via PR text, code, `CLAUDE.md` or symlinks: empty cwd, symlinks removed, read-only tools, deny rules, fenced input, validated and scanned output, no GitHub writes.
- Cost: one Sonnet run per manager-queue head (about 5-10 a day), capped at 10 a day and $1 a run, pace gate.
