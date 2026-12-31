# Self-merge a worker PR (#286)
<!-- Index: Self-merge a worker PR || the four gates, exit codes, limits (#286) -->

A worker merges its own PR, without the manager, when every gate passes. Plan [workers-do-all-work.md](../plans/workers-do-all-work.md) step 3, decision [0052](../decisions/0052-workers-have-full-control.md). The manager grades every merged PR afterwards with `tools/grade-worker-pr N` and writes a [worker-notes](../worker-notes.md) entry per problem.

## Run it

From an up-to-date main checkout, as the worker that owns the PR:

```
git switch main
git pull --ff-only
tools/self-merge-pr --dry-run 12
tools/self-merge-pr 12
```

`--dry-run` checks the gates and stops. It needs `PUBLIC_REPO=owner/repo` in `~/.config/claude-setup/board.env` (or `REPO=` in the environment), like `tools/review-worker-pr`.

## The gates

Cheapest first. The first "no" stops it; anything it cannot read counts as "no" (fail closed).

1. PR: open, not a draft, branch `claudeN/CARD-name` of the account running the tool. A worker merges only its own PR.
2. CI: the head commit's check runs and commit statuses (read over REST, #1374) list at least one check, and every check passed or was skipped. Pending, failed or cancelled -> no.
3. Protected paths: every file of the PR (both names of a rename) goes through `tools/check-protected-paths`, which reads `.github/CODEOWNERS` (howto protect-guard-paths.md, added by #285). A hit -> no; start the PR body with "Protected path: needs the manager's OK (decision [0068](../decisions/0068-manager-merges-protected-prs.md))". No checker in the tree -> no. Two tiers (#1552, decision [0133](../decisions/0133-protected-path-tiers.md)): CODEOWNERS is tier S (exit 1, as above); `.github/protected-tier-p` is tier P, process tools (exit 4 when no tier S path is in the PR). Tier P passes gate 3 but forces gate 4 to block for that PR: it merges only when the auto-review of the head says no-blocking-findings.
4. Self-review: `tools/review-worker-pr N` must say `no-blocking-findings` for the PR's head commit. `changes` or `needs-main-review` -> no.
5. Send-back (#2584, last gate, every path): the newest `[L4 claude]` PR comment must not end with the changes marker while being newer than the head commit date (and than a valid `.ok` file, if any). A push after the send-back clears it. Comments unreadable -> no.

Then `gh pr merge --squash --match-head-commit SHA`, with the head read before gate 1. A push after the gates makes GitHub refuse the merge, so a commit nobody checked never lands.

## Manager merge sweep (#324)

Workers run the tool once, at the end of their run, when CI is often still pending, and their self-review cannot read the private card repo. So the manager account also runs `tools/route-merge-green-prs` on every `claude-wake.timer` tick (after the router), when `MERGE_SWEEP_ENABLED=1` is in `~/.config/claude-setup/claude-wake.env`. It works while the manager session is down.

For each open PR on a `claudeN/CARD-name` branch:

- draft: skipped.
- conflict (DIRTY): not merged; the router hands it back to its worker (fix run, route-prs `fix: conflict`). After the 2 fix runs, a conflict on any card still gets up to 3 rebase runs (not counted in the 2, #667), and a new manager changes review starts one more run, also on a conflicting PR. Then the manager gets a secretary item. A PR with an OK on its head whose rebases are used up gets no more runs either: the sweep logs "has a conflict, waits on the manager" and `worker-alarm` raises STUCK APPROVED after 60 min (#4117, RCA 0043).
- a check still running: wait for the next tick. No check waits for ever (#4310, RCA 0092): a check with a conclusion counts as done whatever its status says (`ci_state.done`), and `tools/route-prs` reruns a check pending over 40 min (`ROUTE_PRS_STUCK_MIN`) once per head, then reports it red: "ci: stuck pending: NAMES".
- a send-back still in the secretary outbox (#4339, RCA 0099): route-prs reads only posted comments, so the sweep also reads `secretary.db` (read-only) for the PR's newest unsent row. If its last line is the changes marker and it is newer than the head commit (or the date is unknown), it logs "send-back queued in the secretary outbox, not merging". A push after the row clears it; once posted, route-prs takes over.
- else `tools/self-merge-pr --owner claudeN --saved-review N`: the same 4 gates. `--owner` sets the branch owner gate 1 expects (only `claudeN` names). `--saved-review` makes gate 4 read the review the router already wrote for this head commit (`pr-N-HEAD12-BODY8.md` in the auto-reviews folder; BODY8 is a hash of the PR body, so editing the body asks for a new review, #635) instead of starting a model call; no review yet means "wait".
- a saved `needs-main-review` (#606): passes gate 4 only when the manager approved this head with `tools/approve-pr N`. That writes `pr-N-HEAD12.ok` (mode 0600, first line `manager-ok #N HEAD40`) into the auto-reviews folder, then posts `[L4 claude] Manager: OK (head 0123abc)` on the PR as a trail for humans only. Gate 4 accepts the file only if it is a regular file (no symlink), owned by the Linux user that runs the sweep, not group- or world-writable, and names this PR and the full head. PR comment or review text never counts: workers and the manager post as the same GitHub login, so a "Manager: OK" comment can be forged. A push after the approval changes the head: approve again. Protected paths still stop at gate 3 (#578). #805: when gate 3 stops a PR that has a valid `.ok` for its head, the sweep queues one secretary alert per head: "PR N: approved but protected; run tools/hand-merge-pr N". No `.ok`: no alert, as before.
- merged: `board verify CARD --no-test "router: merged PR"` (#396: a human-run verify needs `--test FILE`, the How-to-test steps).
- a gate said no: one `[router]` comment on the PR per head commit (state in `merge-sweep.json` in the state folder), with local paths removed. Red CI (#3809): the comment names the failing checks and ends with the changes marker, so the head goes back to its worker to fix and push.

### Manager PRs with an OK file (#732)

The sweep also takes an open PR on a branch that is not a worker branch (the manager's own), but only when the manager approved its current head with `tools/approve-pr N` (the `pr-N-HEAD12.ok` file, same checks as gate 4: regular file, own uid, not group/world-writable, first line `manager-ok #N HEAD40`). It calls `tools/self-merge-pr --manager-pr N`, which checks the `.ok` file first:

- no valid `.ok` (a draft, or the head moved after the OK): skipped, nothing logged, nothing posted.
- draft, conflict or a check still running: skipped silently too.
- else gates 1 (not a worker branch), 2 (CI green) and 3 (protected paths) run as for a worker PR; gate 4 is the `.ok` file alone, no review is read or started. A protected path or red CI gives one log line and no PR comment.
- merged: a title starting `#N` gets `board verify N` with the How-to-test section, like a worker PR. A title with `(part of #N)` only gets a log note.

Each PR gets one plain line in `claude-work.log`, e.g. `merge-sweep: PR 12 (#324, claude3): CI still running, will try again next tick`.

Check: `bash tests/test_route_merge_green_prs.sh` ends with `fail=0`.

## Hand merge guard (#578)

PR 360 was merged with a hand `gh pr merge` and skipped gate 3. The manager may merge protected-path PRs after review (decision [0068](../decisions/0068-manager-merges-protected-prs.md)); a hook now makes that review visible on the PR.

`modules/claude/continuous-work/guard-protected-merge.py` is a PreToolUse (Bash) hook in the manager's settings (installed by `install-continuous-work.sh`; worker accounts do not get it). On a command with `gh pr merge PR` it:

1. reads the PR's head commit and file list (both names of a rename),
2. runs `tools/check-protected-paths` on the list; no hit -> allow,
3. a hit -> allow only if a PR review on that head commit has a body starting `Manager: OK`. A push after the OK needs a new OK.

## The manager OK path (#1751)

A tier S PR or a manager-branch PR needs an OK on its head; for a worker PR the auto reviewer gives it (below). The path is:

1. The manager reviews it and runs `tools/approve-pr N REASON`. That writes the `.ok` file for the head and, for a protected PR, posts the `Manager: OK on HEAD12. REASON` review. REASON keeps its line breaks, so an `Evidence:` list starts a line; an empty or blank REASON is refused (exit 4, #3884); the evidence gate runs before the `.ok` is written, so a refused review leaves nothing behind. `tools/approve-pr N --head SHA REASON` names the head you reviewed: if the PR head moved since, it prints "head moved: reviewed X, now Y", exits 7, writes no `.ok` and posts nothing (#3981); without `--head` its first line names the head it approves. A fix or bug PR whose body has no `RCA: wiki/rca/NNNN-x.md` or `RCA: none WHY` line is refused too (the rca row of `tools/grade-worker-pr`; exit 8, nothing written, no comment); `--over-rca "REASON"` approves anyway and the trail reads "Manager: OK over rca: REASON" (#4337, decision [0299](../decisions/0299-approve-pr-checks-rca.md)).
2. The merge sweep (`tools/route-merge-green-prs`) sees the OK and merges it, through `tools/hand-merge-pr` for a protected PR (#1334).

Auto reviewer (#4369, decision [0302](../decisions/0302-auto-reviewer-replaces-manager-review.md)): for a worker PR on guarded paths, `tools/review-worker-pr` takes step 1. Deterministic checks first: each `wiki/queue/*.steps` gsu-file hash must equal the sha256 of the plain (non-symlink) file at head, with no IP or secret shape; then the GitHub CI result at head (PR code never runs in the reviewer's account; the result is kept as `pr-N-HEAD12.tests.log`). Any finding gives `changes` with no model call. No finding: the model reviews, and its approve runs `tools/approve-pr N --head HEAD12` with the reason "Auto reviewer: no blocking findings; ...". A PR that changes `tools/review-worker-pr`, `tools/approve-pr`, the rubric ([review-worker-prs.md](review-worker-prs.md)), `.github/` or CODEOWNERS keeps `needs-main-review`: the reviewer never approves its own change. `PROTECTED_REVIEW=0` restores the old wait for the manager.

The manager never merges by hand: `deny-pipeline-actions.py` denies `tools/hand-merge-pr`, `gh pr merge` and the REST merge, also behind wrappers (PR 1551). The sweep's alert for an approved protected PR names this path.

#716: even with the OK, a raw `gh pr merge` of a protected PR is denied with a hint. A raw merge skipped `board verify`: PRs 499 (#709) and 491 (#705) were merged by hand, their cards stayed Queued with worker-ok, and the router dry-run would have given them to a worker again. The hand-merge steps are now:

1. Review the PR, post a PR review starting `Manager: OK` on the head commit.
2. `tools/hand-merge-pr N`. First it refuses unless every CI check on the head is finished and green (#1239; the sweep's own tests, SKIPPED/NEUTRAL count as green; no bypass flag): "not merged: CI still running (NAME)" or "CI failed (NAME)", exit 1. Then it runs the guard's own checks (it imports them, so the rules cannot drift), merges with `--squash --delete-branch --match-head-commit HEAD`, then runs `board verify CARD --test FILE` with the PR body's "How to test" section. CARD is the leading `#N` of the title. No such section: `--no-test` plus a secretary alert. A title with `(part of #N)`: no verify, only a note on card N (it stays open). Exit 0 merged, 1 refused, 2 merge or board step failed (re-run `board verify` by hand if the merge went through), 4 usage.

Fail closed: no PR named (`gh pr merge` alone or `$N`), a gh error, or a missing or failing checker -> deny. Text inside quotes or quoted heredocs (a commit message about `gh pr merge`) is not a command and is left alone. `tools/self-merge-pr` and the merge sweep run `gh` from a script, not the Bash tool, so the hook does not see them; their gate 3 already says no.

Limit: the manager and workers share one GitHub login, so the hook cannot tell who wrote the OK. It stops a merge by habit, not a determined bypass (same as "Limits" below).

Check: `bash modules/claude/continuous-work/tests/test_guard_protected_merge.sh` and `bash tests/test_hand_merge_pr.sh` end with `fail=0`.

## Exit codes

- 0: merged (or the dry run passed).
- 1: a gate said no. The output says which and why.
- 2: could not decide (gh, the checker or the review failed, or the head moved). Retry later.
- 4: usage.

## Limits

- Not a hard security boundary: workers push with the same GitHub login as the user, so a worker could run `gh pr merge` by hand. The tool is the procedure; the manager's post-merge grade catches a bypass. The GitHub branch rule (protect-guard-paths.md, layer 2) is the hard layer once workers have their own logins.
- The tool judges the PR's file list, so a PR that edits the tool, the checker or CODEOWNERS is caught only once those paths are in CODEOWNERS (`/tools/self-merge-pr` is a follow-up to #285).

## Check it works

`bash tests/test_self_merge_pr.sh` ends with `fail=0`. It uses the real checker when the tree has it, else a fake.

## Queue check (#338)

`tools/check-queued-cards` runs after the merge sweep on each wake tick when `QUEUE_CHECK_ENABLED=1` is in `claude-wake.env`. Two jobs:

- A Queued card whose number leads a merged PR title ("#338 ...") is moved to Verify with the PR link (`board verify`). This catches cards whose PR merged by a route that did not move the card.
- A Queued card without the `worker-ok` label for over 2 hours (`QUEUE_ALERT_HOURS`) gets one `secretary add-local alert` item naming it, so the manager sees a card no worker can take. The clock starts when the tool first sees the card (state: `queue-check.json`); getting the label or leaving Queued resets it. Cards labeled `blocked` are skipped.

Tests: `tests/test_check_queued_cards.sh` (fake board JSON, gh, board, secretary).

## Stacked PRs (#516)

Stacked worker PRs are fine: a PR may use another worker PR's branch as its base. After the base PR is squash-merged, `tools/retarget-stacked-prs` (same tick, just before the merge sweep, same `MERGE_SWEEP_ENABLED`) sets the PR's base to `main` and replays only its own commits onto `main` (`git rebase --onto origin/main OLD_BASE_HEAD PR_HEAD` in a temp worktree, then `push --force-with-lease`). Base still open: it waits. Base closed unmerged: one secretary alert, no change. Its worker is running a route for that card: next tick. Rebase conflict: the retarget stays, the branch is unchanged, and the router's conflict fix run hands it to the worker.

#911: a merged PR whose body has a heading line `## Needs the manager` (2 or more `#`, any case) gets one manager card: `Manager step from PR N: TITLE`, label `manager`, body = that section (to the next heading of the same level) plus a link. `tools/route-merge-green-prs` opens it after the merge, on both the worker and the manager-branch path. It is idempotent: an open card with that title means no second one. If the card cannot be opened the sweep logs it; the PR is merged and not seen again, so open the card by hand with `tools/board add Queued TITLE -F FILE --label manager`.

#949: a merged worker PR whose saved auto-review of the merged head (`REVIEW_DIR/pr-N-HEAD12-*.md`, newest) starts `[auto-review] changes` gets one Queued card `Review follow-up: PR N (part of #CARD)`, label `worker-ok`, body = the review's `Fixes:` items plus a link (decision 0091: the review only advises, so its findings become work instead of being lost). Items whose first sentence names the "PR body" (stat block, lesson line, evidence wording) are dropped: a merged PR's body no longer matters. Nothing left means no card. Once per PR: `review-followups.json` in the state dir lists PRs already handled. If `board add` fails, the sweep retries it every tick (`review-followup-retry.json`) and queues one secretary alert once the failed tries span 30 min (#3915); the merge still counts. Manager-branch PRs are not covered (they merge only with the manager's OK).
