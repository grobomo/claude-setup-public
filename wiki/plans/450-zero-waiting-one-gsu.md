# Plan: zero "Waiting on user" cards, one gsu (#450)
<!-- Index: Zero "Waiting on user", one gsu || active, #450 -->

Status: done 2026-12-15 (one-shot: merge chain and sort; PRs landed, see #489 #492 #462).

User (#450, 2026-12-15): "I want the number of needs you tickets to go down to 0, and the remaining tickets that need me to go to needs approval status, then ... stack all the needs approval requests into a single stacked deployment and single gsu run".

## Inputs
Waiting on user: #525 #489 #494 #495 #506 #48 #294 #450 #462 #465 #467 #470 #492.
Pending approval: #6 #68 #249 #279 #293.
Open protected PRs (all CI green, all mergeable vs main today):
- approval-queue chain (all edit tools/approval-queue + tests/test_approval_queue.sh): 267 (#462, adds 279/293.steps + allowlist), 269 (#465), 302 (#494, adds 6.steps + allowlist, local-tests.conf), 303 (#495, local-tests.conf)
- router/comms: 274 (#467), 277 (#470), 316 (#506) -- all edit tools/route-cards-to-workers; 274/277 also serve-comms-app.py
- 335 (#525): tools/secretary + install-watch-gsu-runs.sh
- 328 (#516, Queued card): local-tests.conf, wake-idle-claude.sh
- 296 (#489): splits tools/local-tests.conf into tools/local-tests.d/
- 298 (#492): .github/workflows edit, depends on 296

## Phase 1 -- merge (manager, no sudo)
Merging changes repo code only; nothing gains root until a gsu run, so the user's gate stays at gsu. Record this in a decision record (supersedes "protected PRs wait for the user").
Order (one at a time; after each: rebase the next PR on new main, expect real conflicts in tools/approval-queue and allowlist.txt, run its local tests, CI green, merge --squash, board verify with prose test steps):
1. 296 then 298 first: the split ends local-tests.conf conflicts; later PRs move their added lines into tools/local-tests.d/ when rebased.
2. 267 -> 269 -> 302 -> 303 (approval-queue chain). 302 after 267: widen its test 29 to accept the gsu-file step kind; both step kinds (install, gsu-file) must survive the merge.
3. 316 -> 274 -> 277 (router; after each, run tests/test_route_cards_to_workers.sh and one live router run to confirm workers still get cards; revert at once if routing breaks)
4. 335 (then the user-level re-run of install-watch-gsu-runs.sh, by me; no root), then 328
Rollback: any merge that breaks a live tool is reverted by a revert PR; for the approval-queue chain, revert in reverse order.

## Phase 2 -- sort what is left
- Card whose PR merged and needs no root step -> Verify (test steps for the user). Not "Waiting on user".
- Card that needs a root step -> wiki/queue/N.steps via PR (allowlist only) -> Pending approval. Batch cards: #6 (6.steps) and #293 (293.steps). #279's one step is the first line of 293.steps, so #279 is not batched separately; it is verified by #293's result. #525 needs no root (user-level unit re-run). #249 (TOTP) uses gsu-run-private for a new root secret, which a batch refuses by design: separate ask.
- Card that needs the user but not the batch -> Pending approval with a one-line ask in the card: #68 (CA key tap in Actions), #294 (yes/no on per-worker deploy keys, new secret), #48 (phone run of iSH script), #249 (TOTP: private gsu run plus QR scan).
- Cards done by a merge with no user step (#489 #492 #462 #465 #494 #495 #467 #470 #506 #525) -> Verify explicitly.
- #450 itself -> Verify once the board shows 0 Waiting on user.
Target: tools/board list "Waiting on user" prints nothing.

## Phase 3 -- one gsu
- Right after phase 1, and again just before posting: approval-queue plan 6 293 (the sha256 pins in the steps files must still match main; a later PR that touches a pinned file must update its pin).
- approval-queue count, then plan over all Pending approval cards with steps. The batch updates claude-sudo-window itself, so its step goes last in the plan. MAX_CARDS is 5; if more than 5, ask the user before raising the cap (security boundary).
- approval-queue post PLAN on the Approval queue issue: the single ask (hash included). Mention the non-gsu asks (#68 #294 #48) in the same comment so there is one place to read.
- After the user's gsu: approval-queue audit + after; ok cards -> Queued/Verify, failures back with output.

## Checks
- After phase 1: gh pr list shows none of the 11 PRs open; router test passes; workers busy.
- After phase 2: board "Waiting on user" empty.
- After phase 3: approval-queue verify PLAN HASH passes before posting.
