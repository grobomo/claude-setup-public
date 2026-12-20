# 0122: prod moves only after the tap; rollback is a forced push inside the tap (#1451)
<!-- Index: 0122 prod moves only after the tap; rollback is a forced push inside the tap (#1451) -->

Topics: deploy-and-services

Status: accepted (manager decision). Supersedes the "no force push" clause on line 29 of [the versioning plan](../plans/versioning-and-releases.md) (built on [0115](0115-prod-branch-and-releases.md)).

## Context
`tools/promote-release --apply` first pushed `prod`, then filed the tap card. `deploy-fleet` and the customer quickstart follow `prod`, so customers got the release before the user said yes. The plan says the manager never promotes alone. Separately, a rollback moves `prod` to an older tag, which is not a fast-forward.

## Options
- (a) Keep push-then-tap; rollback only by a new patch tag. Breaks the approval rule.
- (b) `--apply` only files the tap card; `--after-tap` re-checks, pushes, then deploys. Rollback is a forced push, allowed only there.
- (c) Rollback by hand in the GitHub UI. Not repeatable, no audit trail.

## Choice
(b):
- `--apply` runs the checks and files the card. It never pushes. The card records the tag, its commit and the prod SHA seen.
- `--after-tap` re-checks that the tag is still at that commit, prod is still at the seen SHA and the audit has no fail row. Then it pushes, then runs deploy-prod. If anything moved: REFUSED, no push.
- `--rollback` stays, with `--force-with-lease` on the seen prod, and only inside `--after-tap`, so every forced push is user-approved.
- The prod ruleset still blocks deletion and blocks force pushes for everyone except the release actor (bypass list). Plan line 29 said "no force push"; this replaces it.

## Why
The user's tap is the only gate between a tagged release and customers, so nothing visible to them may move before it. The lease and the re-checks make a stale card harmless.
