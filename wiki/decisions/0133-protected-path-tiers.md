# 0133: Protected paths in two tiers
<!-- Index: 0133 Protected paths in two tiers || process tools merge via the sweep with the review gate forced to block (#1552) -- proposed -->

Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, tools/check-protected-paths:20); was proposed (2026-12-19, card #1552, P0 #1420)

## Context

Every protected path (.github/CODEOWNERS, decision 0052) needed the manager's hand merge (decision 0068). On 2026-12-19 19 of 55 open PRs were protected (card #1552 data). Most of them were process tools (router, review, stop rules, alarms), not the security boundary. The user asked on #1420 that process-tool PRs merge without the manager's hand.

## Options

1. Keep one tier: every protected PR waits for the manager. Safe, slow.
2. Drop process tools from the list entirely: they merge like any PR, on green CI, with the advisory review (decision 0091). Fast, but a broken router merges without any review.
3. Two tiers: tier S (security boundary) unchanged; tier P (process tools) merges via the sweep, but only with the review gate forced to block for that PR.

## Choice

Option 3.

- Tier S stays in .github/CODEOWNERS: gsu, sudo-window, the sudoers-writing roles, approval queue, worker accounts, agent firewall, the merge guard and checker, self-merge-pr, hand-merge-pr, merge tools, CI and this list. A worker must never be able to loosen its own merge gate.
- Tier P is .github/protected-tier-p: route-*, worker_card.py, review-worker-pr, grade-worker-pr, wiki/processes/, review-worker-prs.md, review-agent/, the stop rules, office-watchdog/, alarm-agent/, worker-alarm.
- tools/check-protected-paths exits 1 for any tier S path (also when tier P paths are in the same PR), 4 for tier P only, 0 for none. Old callers that test "rc == 0" or "rc != 1 -> error" stay closed on 4.
- tools/self-merge-pr: exit 4 passes the path gate and forces gate 4 (self-review must be no-blocking-findings on the head), whatever REVIEW_GATE says. The merge guard (hand `gh pr merge`) treats 4 like 0.

## Why

- Tier P edits still get a model review and green CI, which option 2 drops.
- The tier P list lives under /.github/, which is tier S: moving a path from S to P is itself a manager-merged change.
- A tier S pattern wins over a tier P glob: /tools/route-merge-green-prs stays S though /tools/route-* is P.
- A missing tier P list counts as empty (warning): deleting it needs a tier S change, and test copies of the tree lack it. A list the checker cannot parse fails closed (exit 2).

## Rollback

deploy-main already restarts on main. Follow-up (to file, not built here): a tier P merge that makes the watchdog alarm within 1 h gets an automatic revert card.
