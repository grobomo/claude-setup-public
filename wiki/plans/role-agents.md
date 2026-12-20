# Plan: role agents with memory (#978)
<!-- Index: Role agents with memory (#978) || draft; timer-run roles, wrapper-owned memory, CI role first -->

Status: reviewed by a fresh subagent 2026-12-17, revised. From the user's vision on claude-comms #742: standing "employee" roles that remember what they learned, watch one area, document it in the wiki, and file cards. First role: a CI/devops expert. Plus a manager queue kept apart from the worker router.

## Goal

A role is a small Claude run with a fixed mission and its own memory. It turns signals we already collect into a few well-argued cards and wiki notes, so the manager stops rediscovering the same problems by hand. First role: CI/devops. The user (#742, 2026-12-17): "I want it to be running continuously and monitoring all CI runs for failure".

Done when, over a 7-day trial:
- every failed CI run on the repo is seen by the watcher within 10 min (watcher log);
- every new failure is triaged (classified in the journal) within 1 h;
- at most 3 cards per triage run, none duplicating an open card;
- at least one role card was accepted (manager label removed) and fixed (proposals.jsonl links proposal -> issue -> state).

## Research (2026-12-17)

Official docs:
- Claude Code subagents have a `memory` field (scopes user, project, local); the first 200 lines / 25 KB of the agent's MEMORY.md are injected and Read/Write/Edit are added automatically. Source: https://code.claude.com/docs/en/sub-agents
- The docs do not say whether that memory works for `claude -p` / `claude --agent` runs started by a timer. Not relied on (see Decision 2).

Community opinion (Reddit, not official docs):
- Per-role memory works; keep a small always-loaded index plus details loaded on demand. Only one writer updates shared memory; others file to a pending area. Structured handoffs (status, last_action, next_action, blockers) beat prose summaries, which drift. https://www.reddit.com/r/ClaudeAI/comments/1thi16y https://www.reddit.com/r/ClaudeAI/comments/1urskyb
- Stack Overflow / Server Fault: could not be checked (blocked for my search tool).

Existing projects (web search "claude code role agents github"):
- wshobson/agents: prompt files for devops-troubleshooter and deployment-engineer roles. Useful as prompt input only; not vetted (rule 6), nothing installed.

In-repo patterns reused:
- `modules/claude/daily-reflection/run-daily-reflection.py`: `claude -p --restricted`, read-only tools, MemoryMax scope, max turns, max budget, JSON output. The role runner copies this.
- `tools/report-ci-health` (#960, ci-health.timer, daily): 7-day job trend in `STATE_DIR/ci-health.jsonl`, and it already files one worker-ok card for the worst job. The role reads the trend as context and shares its dedup rule.
- Secretary queue: already the manager's single inbox (PR comments, alerts). The "manager router" is this queue plus a new item kind, not a new router.

## Decisions

1. Continuous = a cheap watcher plus an on-demand Claude run. Why: a Claude session running all day would cost a large share of the weekly limit for mostly idle polling (token-saving rule). The watcher has no LLM: a systemd timer every 5 min lists failed runs (`gh api repos/R/actions/runs?status=failure`, one call), keeps seen run ids, and appends new ones (failed job names + a capped log tail from `gh run view --log-failed`, at most 150 lines) to `inbox.jsonl`. Claude runs only when the inbox has new failures, at most once per 30 min (cooldown), batching what arrived. Roles run on timers, never through the worker router, and never take a card.
2. The wrapper owns memory and all writes. The agent gets Read/Grep/Glob only and returns JSON; the wrapper validates it, writes memory and files cards. Why: least privilege (no Write, no gh) and one writer per memory (community pattern above).
3. Layered memory per role in `~/.local/state/claude-setup/roles/NAME/`:
   - `summary.md`: at most 200 lines, rewritten by the agent each run (returned in JSON); the wrapper rejects a longer one or one that fails the output rules (decision 8) and keeps the old one.
   - `journal/DATE.json`: structured entry per run (status, per-failure class, last_action, next_action, blockers).
   - Each run gets: role file + summary + last 5 journal entries + the role's open cards + the new inbox entries.
4. Role definition is a repo file `modules/claude/role-agents/roles/NAME.md`: mission, inputs, classes, what a good card looks like, limits. Sanitized, publishable.
5. CI triage classes: `main-regression` (failed on main), `flake` (same job failed on 2+ unrelated PRs, or passed on rerun of the same sha), `pr-own` (fails only on one PR: that worker's job, journal only, no card), `infra` (runner, network, quota). Cards only for main-regression, flake and infra.
6. Filing: max 3 cards per run, status Queued, labels `role:ci` and `manager`. The router gives any Queued card without the `manager` label to a worker (tools/route-cards-to-workers step 3, #830), so `manager` keeps role cards away from workers until I review them; approving = removing `manager` (and adding a Plan: spec). No new board status. Dedup by job key against open card titles, the same substring rule as `tools/report-ci-health` `file_card`, so the daily ci-health card and the role never file twins. Wiki notes go as a card "wiki note" with the text, so the manager reviews them before anything lands. Every proposal is logged in `proposals.jsonl` (time, key, issue number) for the done metric.
7. Model and pace: Sonnet, max turns and max budget per run. Skip triage runs while usage-pace says `lean` or `triage` (tools/usage-pace modes); the watcher keeps collecting, so nothing is lost, only delayed.
8. Agent output is untrusted (CI logs can carry injected text). The wrapper: caps title 100 and body 4000 chars; strips `@` mentions; allows only labels from a fixed list; writes bodies to tempfiles, never shell arguments; rejects summary.md lines that look like instructions to other agents ("ignore", "you must", tool names) and logs the reject.
9. Secrets stay out of reach: `--add-dir` only the state dir and the repo; board.env, `~/.config/gh`, and `~/.claude` are never added; the run uses the existing headless sandbox pattern (MemoryMax scope, `--strict-mcp-config`, `--disallowedTools mcp__*`).
10. Manager queue: each filed card also becomes a secretary item of a new kind `role` (add to `LOCAL_KINDS` in tools/secretary), handled with next/done. No second router.

## Phases (each a worker card, Plan: spec)

1. Watcher: `watch-ci-failures.py` (no LLM), seen-set, `inbox.jsonl`, capped log tail, timer every 5 min, STOP-ALL respected. Tests with a fake `GH` (new run appended once; seen run skipped; API error logs and exits 0).
2. Runner skeleton: `run-role-agent.py NAME` (copy of the reflection stage call), JSON schema check, decision 8 sanitizing, dry-run that prints proposed cards. Tests with a fake `CLAUDE_BIN` (bad JSON, long title, @mention, unknown label).
3. Memory: summary + journal layout, caps, reject rules, last-5 loading. Tests.
4. CI role file + trigger: inbox -> runner with 30 min cooldown and pace skip; inbox entries marked triaged. Tests.
5. Filing: dedup (same input twice files nothing), board add Queued + `role:ci` + `manager`, `LOCAL_KINDS` += `role`, `proposals.jsonl`. Test with a fake board.
6. Install script, README, dependencies/inventory rows; enable timers.
7. Week trial, then a review card: done-when numbers, cost per run, memory quality. Decide keep / tune / second role.

## Risks

- Noise: a role that files weak cards costs manager time. Mitigation: 3-card cap, dedup, `manager` label until my yes, trial review.
- Memory drift: summary grows stale. Mitigation: structured journal is the source of truth; summary capped and rewritten each run.
- Cost: Claude runs only on new failures, 30 min cooldown, budget cap, pace skip.
- Prompt injection via CI logs: decision 8 and read-only tools.
- Overlap with report-ci-health: shared title dedup (decision 6); the daily report stays the trend view, the role is the per-failure view.

## Open (not blocking)

- Second role candidates after the trial: UX walker (#914), security/updates watcher.
