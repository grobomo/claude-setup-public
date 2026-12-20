# 0048: L1 dispatches worker cards, I check afterwards
<!-- Index: 0048: L1 dispatches worker cards, I check afterwards (#264) || accepted (L1 = now L2) -->

Status: accepted 2026-12-13. Supersedes the triage gate in [route-cards-to-workers.md](../plans/route-cards-to-workers.md) ("I add `worker-ok` at triage", and route-start needing my Plan). Plan: [l1-dispatch.md](../plans/l1-dispatch.md).

## Context
claude2 sat idle 00:35-01:30 on 2026-12-13 while three labelled cards waited: each needed my Plan comment, and I was busy. The user, #264: the router should dispatch; "your job is monitoring processing and thinking of how to improve them".

## Options
1. Keep my gate, write Plans faster. Still a bottleneck; the user said no.
2. Label every Queued card. Sends sudo/secret/decision cards to a worker.
3. L1 decides at triage and writes a brief; a plain-code deny check (both at label and at start) keeps risky cards with me; the PR gate stays.

## Choice
Option 3.

## Why
- The gate that protects the server is at the PR (my review, tools/ship) and in the worker's separate user, not at task pickup. A bad L1 call costs one worker hour, not damage.
- Community view (opinion, not docs) in [claude-oversight.md](../plans/claude-oversight.md): put the gate outside the agent, at the merge.
- A periodic sweep (not only new-issue triage) so no card is missed when L1 was capped, paused or failed.
