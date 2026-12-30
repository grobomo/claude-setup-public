# RCA 0079: a conflict rebase waited for its busy owner while a peer sat idle
<!-- Index: RCA 0079: conflict rebase waits for owner || fix runs were tied to the PR's owner, so a CONFLICTING PR waited while a same-host worker was idle (#4241, #4202) -->

## Symptom
The router printed "#4174 claude5: PR needs a fix; worker busy, next run" in the same check that printed "claude4: idle, no P0 card to start". The PR was CONFLICTING: it could not merge until claude5 finished its current card, often 30+ minutes, while claude4 did nothing.

## Cause chain (5 whys)
1. Why did the PR wait? `fix_pr` in tools/route-cards-to-workers deferred every fix while the route row's worker had a running card (#275: one process per worker).
2. Why only that worker? A fix run was modelled as "the owner continues its own card": the route row names one worker, and tools/route-start `fix_prompt` checks the PR with `own_pr(worker, ...)`, so any other worker was refused.
3. Why was that rule never split by fix kind? Red CI and manager send-backs need the owner's context (what the change is for), so the owner rule was right for them and was applied to all fixes.
4. Why does a conflict rebase not need the owner? It is bounded and mechanical: rebase on origin/main, update the diff stat, push with lease. Any worker on the same host can fetch the branch from origin.
5. Why did nothing catch it? No check compares "fix deferred" with "a worker idle" in one run; both lines were logged but never joined.

## Why the system let it happen
Ownership was a single column (routes.worker) with no notion of a lent run, so borrowing needed a schema change nobody had made.

## Fix (#4241)
- A conflict-only fix (fix "conflict", no change request) whose owner is busy goes to an idle worker on the same host (`rebase_peer`: no running card, split or pin step, not stopped, room and limits ok). Kill switch: ROUTE_REBASE_BORROW=off.
- The run is recorded in table rebase_borrows; the card gets a note naming the borrower; when the run ends `hand_back` puts the owner back on the route row.
- route-start checks the owner's PR (ROUTE_FIX_OWNER) and refuses a lent run for anything but a plain conflict; the prompt tells the peer to rebase only.
- Red CI and send-backs still wait for the owner. A peer on another host is never used (its clone and login are separate).
- Test: tests/test_route_conflict_rebase_borrow.sh.
