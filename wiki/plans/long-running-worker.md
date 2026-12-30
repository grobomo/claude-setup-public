# Plan: long-running higher-effort worker (#4320, part of #1728)
<!-- Index: Plan: long-running higher-effort worker (#4320) || planned, not built -->

Topics: workers

Status: planned (no build in #4320). Decision: wiki/decisions/0295-long-running-worker.md.

## Why
The user (2026-12-30 10:53 CST, card #4320): "If the manager needs a long-running session with higher effort to do work instead of worker Claude -p runs, then manager needs to build a long running worker with higher effort to do those task. MANAGER MANAGES".

Today every worker run is one-shot `claude -p` at low effort: `effort()` in tools/route-start returns "low" when ROUTE_EFFORT is unset (#1104), and modules/runner/roles/builder.json caps a run at `time_limit_s` 3600 and `max_turns` 80. Work too big for that falls back to the manager label (261 open, dl-6328364f; RCA 0091 in open PR 3882 for the 2-of-2 case). Decision 0123 says the manager delegates, so a too-big card needs a worker, not the manager.

## Research (rule 7)
- Docs (code.claude.com/docs/en/headless): "Use `--continue` to continue the most recent conversation, or `--resume` with a session ID to continue a specific conversation." Works in `-p` mode, so a run can be a chain of resumed `-p` calls.
- Docs (code.claude.com/docs/en/cli-reference): `--max-turns` "Limit the number of agentic turns (print mode only). No limit by default."; `--effort` takes `low`, `medium`, `high`, `xhigh`, `max`; "Available levels depend on the model". `--session-id <uuid>` fixes the id up front (`claude --help` on this host).
- Docs (code.claude.com/docs/en/headless, /costs): `-p` sessions auto-compact by default ("use `auto`"); `--autocompact <auto|tokens>` sets the window. A long chain does not need a hand-made summary step.
- Global rule (calibration 2026-12-06): prefer "fresh sessions with a written state handoff over `--continue`" ("keeps context bloated and is fragile"). This weighs against one endless session.
- Reddit (community opinion, not docs; broker summary #3032, r/ClaudeAI): no comment backs either side of resume vs fresh+handoff. One post ran reviews in fresh sessions with no earlier context, fixing findings over several rounds (supports fresh links + handoff). One promotional post claims persistent sessions are about 10x cheaper; unverified, ignored. A cross-session thread advises a deterministic Stop hook so a turn cannot end on a failing test, and default permission mode for peer messages; both fit (b) and (e). Threads: reddit.com/r/ClaudeAI/comments/1yxdwsy (fresh reviews), reddit.com/r/ClaudeAI/comments/1yxbv6o (Stop hook). Gap: threads on compaction and `claude -p` not fetched; phase 0 asks again. Stack Exchange and "<topic> github" search: not run in this card (worker has no general web search); phase 0 re-checks before build.

## (a) Which cards go to it (checked in code)
A card is long-run when ANY of:
1. its spec has a line starting `Long-run:` (the manager or planner writes it with a reason);
2. it failed 2 of 2 normal runs (the #4308 counter in tools/route-cards-to-workers, open PR 3882) and its last failure was a cut-off (time limit or max turns), not a test failure.
A pure test-failure 2-of-2 stays on the #4308 path (one hand-back to a normal worker).

## (b) Session shape, effort, cost
- Choice: a chain of resumed `claude -p` calls on one session id, not one persistent interactive session. Each link is a normal router run (same lease, scope, kill timers) with `--resume ID`; the chain ends on a PR, a FLAG, or the link cap.
- Why: each link keeps today's watchdogs (time_limit_s, kill_after_s, lease_ttl_s); a crashed link is resumed, not lost; auto-compaction handles context. One endless session has no lease or kill timer and breaks the "fresh session + handoff" rule.
- Each link writes a handoff note (commit + `HANDOFF.md` on the branch) before it ends, so a lost session id can restart fresh from the branch.
- Effort: `high` by default, `xhigh` when the spec says `Long-run: xhigh`. Never `max` without a decision.
- Caps per card (new role file modules/runner/roles/long-runner.json): `time_limit_s` 3600 per link, `max_turns` 200 per link, at most 6 links (6 h). Numbers are UNMEASURED until phase 1 measures them.
- Cost: at most 1 long-run card at a time, and only when the weekly usage check (plan claude-usage.md) is under its warn line; above it, long-run cards wait in Queued (not the manager).

## (c) Account
An existing worker account in a new mode (a role), not a new account. A new account needs the user (sudo, secrets: a gsu step). The router already picks per-role flags (#1771); the long-run role is one more role file. If phase 1 shows one shared worker starves normal cards, a dedicated account becomes a later card with a gsu steps file.

## (d) Label and routing
- New label `long-run`: only the long-run role takes it; normal workers skip it (like `manager` today).
- The router, not a worker, sets it (#1246): on rule (a)1 at queue time, on rule (a)2 in the #4308 failure path instead of the manager label.
- After the long-run chain fails (cap reached with no PR), the card gets the manager label with the chain's handoff note, so the manager sees why. That is the only manager fallback left.

## (e) Boundaries
Same as every worker: no sudo, no customer credential, no secrets in the env, root only via gsu steps files under "## Needs the manager", same scope/memory/tasks limits as builder.json. Higher effort changes thinking, not rights.

## (f) Test: manager label is never the fallback for a too-big run
New test tests/runner/test_long_run_routing.py (phase 2): fake route DB; a card cut off 2 of 2 by the time limit must get `long-run`, never `manager`; a `Long-run:` spec card must never be taken by a normal worker; a failed long-run chain is the only case that gets `manager`. Mutation check: swap `long-run` for `manager` in the failure path; the test must fail.

## Phases
Phases with done checks (section g).
0. Research left (Stack Exchange, "<topic> github", Reddit summary). Done: this page updated with links.
1. Role file long-runner.json + `--resume`/`--session-id` link chaining in tools/route-start, behind ROUTE_LONG_RUN=0 (off). Done: a throwaway run on a test card chains 2 links on one session id (log shows the same id), and tests pass.
2. Label routing in tools/route-cards-to-workers (rules a1, a2, d) + the test in (f). Done: test passes and the mutation fails it.
3. Turn on for 1 card at a time with the usage gate. Done: one real too-big card ends in a PR with no manager label; the manager-label count from dl-6328364f goes down week over week.

Not in scope: the effort picker (#4012), spec runs.
