# 0038: a router change merged before the remote worker-ctl could take it
<!-- Index: RCA 0038: remote starts fail "bad command" after PR 3616 || new caller, old root-owned callee; no parallel change, no gate, no alarm -->

Found: 2026-12-29 02:54 CST, by the manager, reading PR 3616 (#4011) for a secretary item. Fix: delegate dl-9e0088fd (B+C+D) and dl-bf34edd0 (E). Stopgap 03:16 CST: ROUTE_EFFORT=off on the manager host, so the router sends no EFFORT token.

## Symptom
From 02:39 CST every remote start fails. claude-work.log has 7 lines like "#3950: fix start failed: remote start rc=2 worker-ctl: bad command" by 02:54 (#3945 x2, #3950 x2, #3946, #4010). The fix runs of four remote PRs cannot start. No new remote card was tried in that time (claude5: nothing startable, claude6: pinned), so new starts would fail the same way.

## Timeline (CST)
- 02:19 auto-review of PR 3616 at 9d0a413, fix 3: "deploy the remotes before merging".
- 02:33 second auto-review, same head: "no-blocking-findings", 2 nits, deploy point gone. Its approve verdict wrote auto-reviews/pr-3616-9d0a413407b0.ok ("manager-ok").
- 02:35:16 merge sweep: "all gates passed, merged"; 02:35:26 "manager step card opened" (after the merge).
- 02:39 first "bad command".

## Cause chain
1. Why do starts fail? Since PR 3616 the router sends `start USER CARD EFFORT` (route-cards-to-workers, "eff = route_start_mod().effort()"). The root-owned worker-ctl on the remote hosts is the old copy. It allows only `start USER CARD` and answers "bad command".
2. Why is the remote copy old? Only the deploy-fleet workflow (or root by hand on each host) updates it. deploy-fleet runs only on main (`if: github.ref == 'refs/heads/main'`) and waits for the user's tap (environment "fleet", required reviewers). So "deploy the remotes BEFORE merging", as the PR body asked, could not happen without the user. That breaks the 2026-12-28 rule: nothing critical may depend on an approval.
3. Why did the change need the new callee first? It was not a parallel change (expand, migrate, contract). The caller sent the new token with no check that the remote takes it, and no fallback.
4. Why did the merge go ahead? No gate reads "deploy first". A re-review of the same head does not see the earlier review's open findings, so the 02:33 review approved what the 02:19 one blocked. worker-ctl and worker-launch run as root on the remote hosts but are not protected paths (`check-protected-paths` exit 0), so a model review alone was enough.
5. Why did nothing catch it? No test runs the new router against the worker-ctl that is deployed (or on main). After the merge, "bad command" is only a log line: no alarm, no card. The manager found it by chance about 15 min later.

## Options (research, rule 7)
- A. Router retries once without the new token when the answer is "bad command". Quick, but every start after a change costs a failed ssh call.
- B. Capability probe: worker-ctl answers `caps` (or `status` lists what it takes). The router sends EFFORT only to hosts that list it. An old worker-ctl says "bad command" to `caps`: treat that as "no caps". Expand first, then migrate, as parallel change says.
- C. Cross-version test in CI: the router's remote path against the main copy of worker-ctl and against an old-style stub. Fails when a caller change needs a new callee.
- D. Alarm: a "bad command" from worker-ctl opens one P0 card (protocol mismatch), with the host and the command.
- E. Re-review of the same head carries the earlier review's findings and must say which are resolved (review-worker-pr).
- F. Add modules/remote-workers/worker-ctl and worker-launch to a protected tier (a security boundary change: needs the user's yes).

Community opinion (Reddit, r/ExperiencedDevs "API compatibility testing", not official docs): teams check client requests against the spec the running server publishes; one warns of "specs far out of date with the code", so ask the deployed side (B), not only a copy (C). No thread covered a new client falling back to an old server.

Choice: B + C + D now (one card, router side), E as its own card, F proposed for the user. B ends the harm with no tap: remote runs use the model default effort, as before PR 3616, until deploy-fleet runs.

Sources:
- https://www.martinfowler.com/bliki/ParallelChange.html
- https://docs.gitlab.com/development/multi_version_compatibility/
- https://reddit.com/r/ExperiencedDevs/comments/1vp2vbp/api_compatibility_testing/
