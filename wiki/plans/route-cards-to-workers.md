# Plan: the secretary routes cards to workers (#239)

Status: reviewed 2026-12-12 by a fresh subagent (findings folded in below); build next. The user, #239: "I think the secretary should be in charge of routing the work to both you and claude2"; claude3/4 later, then I become manager.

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

## Review findings (fresh subagent, 2026-12-12)
- Run record: a `routes` table (card, worker, started, pid, state, PR). Idle = no row in state running/review. A row closes only on a PR URL.
- Crash / no PR: dead pid and no PR -> comment on the card, card back to Queued, failure count +1; 2 failures -> remove `worker-ok`.
- Two wake runs: `flock` on the db for the whole route run; UNIQUE(card) row inserted before the worker starts.
- User moves/closes the card: each run re-reads assigned cards; closed, not in Now, or label gone -> stop the worker, free the row, note it.
- Usage limit: skip routing above a set limit %; a limit exit is "retry later", not a failure.
- Decision needed mid-card: the worker comments and exits; route moves the card to Waiting on user and frees the worker.
- Token: check claude2 can push/open PRs (claude2-real-work step 2) before turning on; fallback = local diff handoff like tools/run-worker-exam (no token).
- Agent field: set by route (not board focus) for worker cards.
- Review load: run grade-worker-pr and draw-shadow-redo automatically when a worker PR opens.

## Steps
1. Label `worker-ok` in claude-comms; triage rule written in the secretary README.
2. `tools/secretary route --dry-run` with the routes table and flock: prints who would get what. Tests: idle/busy worker, label missing, card already assigned, priority order, two parallel runs (one assignment), crash with no PR, stale row, card closed/moved, limit high. Mutation per guard: each removed guard fails a test.
3. Pre-check the claude2 token (or switch to local-diff handoff). Then turn it on in the wake timer; report each assignment on the card ("claude2 took this").
4. After 10 routed cards: post review minutes and rejects on #239.

## Undo
Remove the route call from the wake run; the label stays harmless.

## Build notes (step 2, 2026-12-12)
Deviations from the steps above, and why:
- A separate script, `tools/route-cards-to-workers`, not `secretary route`: the secretary is already 1110 lines, and the router has its own state (routes.db) and lock. Board data comes from a new read-only `tools/board cards-json`; PRs from `tools/route-prs` (branch `WORKER/CARD-*` on the public repo).
- Built in step 2: the routes table, flock, failure count, card closed/moved/unlabelled -> stop, limit skip, `--dry-run`. Tests: `tests/test_route_cards_to_workers.sh` (24 checks, every guard mutation-checked).
- Moved to step 3: "decision needed mid-card -> Waiting on user", setting the Agent field, and running grade-worker-pr automatically. They need the side-effect adapters (`route-start`, `route-stop`, `route-act`), which do not exist yet; until then only `--dry-run` is safe.
- `board move N Now` is refused by design (#219: Now is set by tools/doing). So `route-act move N Now` must use another path (the Agent field, or a worker-aware Now). To decide in step 3.
