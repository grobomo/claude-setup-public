# 0224 Review shadow: the review agent's draft is the hub verdict (#3073)
<!-- Index: 0224 Review shadow verdicts || accepted-by-worker, pending manager review -->
Topics: workers testing

Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, modules/review-agent/brief-manager-pr:33); was proposed 2026-12-25. Part of #1728 (card #3073).

## Context
The merge pair (modules/phase5/merge_hub.py) reads a hub verdict per head sha (GET /verdicts). With the `review` switch at shadow, nothing wrote those verdicts, so the shadow had no rows to compare with what the manager did.

## Options
1. A new reviewer run per CI start: a fresh model call for every head. Costs a model run per push, mostly on heads nobody waits for, and duplicates the review agent.
2. The review agent's draft: brief-manager-pr already drafts ok/changes/unsure for each head that waits on the manager; post ok as approve and changes as reject.
3. No review shadow: go from old to new blind.

## Choice
Option 2. Under shadow only (`tools/cutover get review`), ok -> approve, changes -> reject, reason "review-agent draft", Idempotency-Key verdict-PR-HEAD. unsure and no-brief post nothing. A hub error never stops a brief. Under shadow a PR merged or closed less than 60 min ago is still drafted (no brief item) so fast merges still give a row; older ones are skipped as before. Heads the daily cap skips go to capped.jsonl, so a missing row can be told apart from a disagreement.

## Why
No new model cost and no new agent: the draft exists already. Option 3 gives no evidence before cut-over (rule: shadow before new, #1799). The idempotency key makes a retry on the same head harmless.
