# Plan: the secretary routes cards to workers (#239)

Status: draft 2026-12-12. The user, #239: "I think the secretary should be in charge of routing the work to both you and claude2"; claude3/4 later, then I become manager.

## Problem
claude2 sat idle while Queued grew: it got a card only when I remembered to start it (#239). Nothing picked its next card.

## Design
1. Triage marks the card. When I triage a card (L1 role, #245), I add the label `worker-ok` if it needs no sudo, no secrets, no publishing, no user decision, and fits the size limit (one PR, about 300 changed lines). Default: no label, so the card stays mine. A wrong "no" costs speed; a wrong "yes" is still caught at my PR review.
2. The secretary assigns. A new step `tools/secretary route` (run by the existing claude-wake.timer, no new timer):
   - A worker is idle when it has no open PR waiting for my review and no running `claude` process.
   - For each idle worker: take the top Queued card by priority (same order as `tools/board list`) that has `worker-ok` and no Agent yet. Set Agent, move it to Now for that worker, and start the worker on it (`tools/as-claude2 route-N claude -p ...`).
   - Never more than one card per worker at a time; a card is assigned once (a lock row in the secretary db).
   - Everything else stays mine, as today.
3. I stay the gate. Every worker PR: `tools/grade-worker-pr`, `tools/draw-shadow-redo`, my review, `tools/ship` (oversight plan). When a worker PR is shipped, the worker is idle again and the next route run gives it a card.
4. More workers: the same loop over a list of worker users (claude2, later claude3/4); no other change.

## Why this way
- Labels at triage, not a guess at route time: the secretary is a script, and it cannot judge "needs sudo". Triage is already done by me per card, so the extra cost is one label.
- One card per worker plus the PR gate keeps review load visible: the oversight plan predicts 3-4 workers fill my review time.
- Community view (opinion, not docs) is already in [claude-oversight.md](claude-oversight.md) and [claude2-real-work.md](claude2-real-work.md): one task = one branch = one session, a gate outside the agent, 3-4 sessions as a common ceiling.

## Steps
1. Label `worker-ok` in claude-comms; triage rule written in the secretary README.
2. `tools/secretary route --dry-run`: prints who would get what. Tests: idle/busy worker, label missing, card already assigned, priority order. Mutation: drop the busy check, a test must fail.
3. Turn it on in the wake timer; report each assignment on the card ("claude2 took this").
4. After 10 routed cards: post review minutes and rejects on #239.

## Undo
Remove the route call from the wake run; the label stays harmless.
