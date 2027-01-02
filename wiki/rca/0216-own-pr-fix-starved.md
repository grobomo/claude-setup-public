# RCA 0216: a busy worker's own PR send-back never got its fix run (#4873)
<!-- Index: RCA 0216: own PR fix run starved while its worker starts new cards || fixed in #4873, part of #1728 -->

Found: delegate dl-92f1564e (card #4873).

## Symptom
PR 4249 (#4759) sat about 16 h with a changes verdict and no fix run, until a takeover merged it (#4842). The watchdog's OLD PR item for PR 4263 (#4772) names the same owner. All that time the owner kept starting new P0 cards.

## 5 whys
1. No fix run: nothing in the router started one for that PR.
2. When the fix run ends, the card's route row is dropped, so the normal check() review/fix loop no longer walks the PR (an "orphan" PR).
3. Three rescue paths exist, and all skip this case: orphan_sendback (#1542) runs only when the worker has no P0 card to start; the #1649 adopt path needs the card in Queued (it was in Now); now_orphans (#1756) skips a Now card with an open PR.
4. Each path was added for one narrow case (p0-standby, Queued adopt, Now with no PR), and none covered "worker busy with new cards".
5. The merge sweep and assignment-check saw the PR but only alerted, and the alert said "unhold the card" when there was no hold label, so the reader went looking for the wrong fix.

## Why nothing caught it
No test had a worker with both a startable card and its own orphan send-back. The alerts went to the manager, who was also busy.

## Fix (#4873)
- tools/route-cards-to-workers: before a worker starts any new card (P0 or not, not assigned), orphan_sendback(sendback_only=True) runs: its own open PR with a changes verdict (also with a conflict) gets the fix run first. Red CI alone still waits (held as before). The #1649 adopt path stays p0-standby only.
- tools/route-merge-green-prs: the no-route log line now says the card has no route row (move it to Queued or close the PR), not "unhold".
- Tests: tests/test_route_p0_orphan_standby.sh F1-F3.

## Options not taken
- Keep the route row while the PR is open: touches every place that drops a row (done, cap, stop), a larger change with more risk.

## System that prevents it
The rescue now runs on the path every busy worker takes (before a new card start), not only on the idle path. Fixture tests F1 and F2 fail if that call is removed (mutation checked in #4873).

Enforced by: tests/test_route_p0_orphan_standby.sh (F1, F2)
Proof signal: PRs with a changes verdict and no fix run over 60 min: 0
Check: manual the enforcing test runs over 55 s so it cannot be the check
