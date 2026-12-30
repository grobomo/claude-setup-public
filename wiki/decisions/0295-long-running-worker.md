# 0295: too-big cards go to a long-running higher-effort worker, not the manager (#4320)
<!-- Index: 0295 Too-big cards go to a long-run worker role, not the manager (#4320) -->

Topics: workers

Status: accepted, 2026-12-30 (card #4320, the user's words below). Plan: wiki/plans/long-running-worker.md.

## Context
The user (2026-12-30 10:53 CST): "If the manager needs a long-running session with higher effort to do work instead of worker Claude -p runs, then manager needs to build a long running worker with higher effort to do those task. MANAGER MANAGES".

Worker runs are one-shot `claude -p` at low effort (tools/route-start `effort()`), capped at 3600 s and 80 turns (modules/runner/roles/builder.json). Too-big cards fall back to the manager label. Decision 0123: the manager delegates work, it does not do it. Decision 0293 (open PR 3887): new asks to the user are capped, so this must not add asks either.

## Options
1. Raise the caps for all workers. Costs more on every routine card; still one shot.
2. One persistent interactive session. No lease or kill timer; against the "fresh session + written handoff" rule.
3. A long-run role on an existing worker account: a chain of resumed `claude -p` links (`--resume`, code.claude.com/docs/en/headless) at high/xhigh effort, with a `long-run` label. Chosen.
4. A new worker account for it. Needs sudo and secrets (the user); later, only if 3 starves normal work.

## Choice and why
Option 3. It keeps every existing watchdog per link, needs no new account or rights, and replaces the manager label as the fallback for a too-big run. The manager label stays only for a failed long-run chain.

## Consequences
- New label `long-run`, set only by the router.
- Usage gate: one long-run card at a time, paused above the weekly warn line.
