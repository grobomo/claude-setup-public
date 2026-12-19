# 0081: the merge step flips "manager accepts on merge" records (#765)
<!-- Index: 0081: the merge step flips "manager accepts on merge" records (#765) -->

Status: accepted 2026-12-16 (manager, on merge of PR 545); was proposed 2026-12-16 (claude2, card #765; manager accepts on merge). This record flips itself when its PR merges.

## Context
Worker records say "Status: proposed ... manager accepts on merge", but nothing flipped them after the merge, so the wiki showed merged decisions as open (0066, 0067, 0076, 0078, 0079 on 2026-12-16).

## Options
1. The worker writes "accepted" in the PR: wrong before the merge, and a closed PR leaves a false record.
2. The merge tool adds a commit to the PR branch before merging: moves the head, so CI and the saved review no longer match (`--match-head-commit`).
3. After the merge, a commit on main through the GitHub contents API (`PUT repos/R/contents/PATH` with the file's sha). One file, no local clone, no push; a changed file makes the call fail (409) instead of overwriting.
4. A follow-up PR per record: one more PR to review and merge for a one-line status change.

## Choice
Option 3, in one tool `tools/accept-merged-decisions`, called by both merge paths of the manager account: `route-merge-green-prs` (worker and manager PRs) and `hand-merge-pr`. Not in `self-merge-pr`: workers never commit to main. Only files the PR ADDED are touched, and only when the Status paragraph starts "Status: proposed" and says "manager accepts on merge"; records that wait on the user never say that.
A miss (API error, a record merged another way) is caught by the daily health check `decisions-accepted`, which opens a card; `--local FILE` fixes it in a normal PR.

## Limits
- Main gets commits outside a PR (one per record). The ruleset allows it (it blocks only deletion and force push); a later rule "require a PR" would make the call fail, and the health check would say so.
- The wiki index line of a record is not changed (some say "-- proposed"); the record itself is the source.
