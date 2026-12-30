# RCA 0103: worker PRs waited on the manager's review
<!-- Index: RCA 0103 Worker PRs waited on manager review (#4369) -->

## Symptom
1496 of the last 2000 router decisions were holds "waiting for my review" (card #4369). The user, 2026-12-30: "stop reviewing workers!!!! automate it!!!". Hours per day of waiting over 7 days: not measured here (a worker has no router log); the manager adds the number from the router log.

## Cause chain
1. Every worker PR waited for a verdict from the manager session.
2. The automatic reviewer (tools/review-worker-pr) was built as "shadow mode (3b-0)": it wrote a file, and the manager still decided.
3. It gave a PR on a protected path the verdict needs-main-review with no model call, so those PRs always waited for the manager.
4. Shadow mode had no promotion date or test, so nobody was assigned to promote it.
5. The only alarm was a PR cap, removed in decision 0108; nothing measured the hold share.

## Why the system allowed it
The router counted a hold as normal progress. No signal said "most decisions are waits on one person".

## Fix (this PR, first part)
Decision 0301. The reviewer reviews guarded PRs: deterministic root-file checks, kept run-local-tests at head, then the model. Approve goes through tools/approve-pr; a finding removes the .ok files and the router posts the send-back. Hold text: "waiting for the auto reviewer".

## Still open (split)
Flake rerun, the 30 min no-verdict pain signal that files a worker card, and an alarm when holds pass a share of decisions.
