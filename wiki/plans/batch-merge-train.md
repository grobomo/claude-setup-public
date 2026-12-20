# Plan: batch merge train -- one CI run for several approved PRs (#1342)
<!-- Index: Batch merge train (#1342) || one CI run for several approved PRs; phase 0 (#1357) cuts sweep refreshes first -->

Status: reviewed 2026-12-18 (fresh subagent); phase 0 filed as #1357. Phases 1-4 start only if phase 0's measurement says CI still cannot keep up. Supersedes the serial part of decision 0114 once phase 1 writes the new decision record.

## Goal

The serial train (decision 0114) runs a full CI on current main for every PR, one PR at a time. On 2026-12-18 04:00 CST it held 39 approved PRs, CI had 85 queued runs, and one PR waited 35 min for its turn's checks to start. At about 20-40 min per PR, 39 PRs take 13-26 h; workers idle on cards whose PRs wait (router dry run: 7 worker-ok cards blocked on queued PRs), and the watchdog raises an OLD PR alert per PR.

Done when:
- k approved PRs (k up to 4) merge after one green CI run on the exact tree main ends up with;
- the #1281 rule still holds in spirit: no tree lands on main that CI did not pass;
- a red batch falls back to smaller batches, never to merging untested trees;
- every PR still merges as its own squash commit, so cards, decision records and board verify work as today (hand-merge-pr steps 2-4).

## Why not the other options

- GitHub merge queue: organization repos only (decision 0114, option a).
- One batch PR merged instead of k PRs: merges are squash (hand-merge-pr step 2), so the k PRs would not show as merged and their cards would not move.
- Relax the guard by file overlap: misses cross-file breaks (0114, option c).
- More CI slots: paid runners or self-hosted runners; self-hosted runners on a public repo run untrusted PR code (security boundary). Not in this plan.

## Design

1. Pick: the first k PRs in train order that have a manager OK on their head, green CI on that head (any base), and a clean auto-review.
2. Build: in a temp worktree at origin/main (sha M), apply each PR's squash in order (`git merge --squash` of the head, then commit with the PR title). A PR that conflicts is dropped from the batch (it goes back to the serial path, which will ask for a rebase). Result: commit B with tree T, and the tree T_i after each squash i.
3. Test: open a draft PR from `batch/M-short` (local-tests runs on pull_request only, no workflow_dispatch). Record main's sha at the run; the result counts only while main is still M. The router and sweep must ignore `batch/*` PRs. Wait for all required checks.
4. Record: on green, write a batch token: {base M, ordered PR numbers and heads, tree T, CI run ids}, stored where hand-merge-pr reads it (manager state dir; the PR comment carries a copy for the record).
5. Merge: for each PR in order, hand-merge-pr runs with `--batch TOKEN`: it accepts the PR when main equals M plus the earlier batch PRs (by squash), the PR head is unchanged since the token, and all other checks (manager OK, auto-review, send-backs) pass as today. Step 1b (#1281) is replaced only under a valid token.
6. Check: after each merge i, main's tree must equal T_i (catches a differing GitHub squash at the first PR, not the last). On a mismatch: alarm, stop the train, no further batches until L4 looks.
7. Red batch: split in halves and retry each half (bors-style bisect); a single red PR goes back to its worker as a CI failure.

## Phases

0. Phase 0, cheap fix first (#1357, worker): the review found the main CI multiplier: the merge sweep runs `gh pr update-branch` on every approved PR that is behind main, each tick (claude-work.log: about 30 calls per hour, 4 workflow runs each). One refresh slot (oldest approved PR first) cuts that to about one CI run set per merge. Measure for a day: if PRs then wait less than 30 min each, stop here and close the batch phases as not needed.
1. Phase 0b, spike (manager, 30 min): trigger the required workflows on a non-PR branch (workflow_dispatch vs draft PR; local-tests runs on pull_request only), and confirm squash-merging a PR that is behind main gives the same tree as the local squash. Write the decision record (supersedes 0114's serial part).
2. Phase 1, build the batch (worker): tools/build-merge-batch -- steps 1-4, dry run by default, tests with a fake gh and a temp repo.
3. Phase 2a, batch lock (worker): one merge lock shared by the serial path, deploy-main and hand merges; the sweep skips every PR named in a live token (it must not update-branch them).
   - Done in part (#1363, pulled ahead): `tools/merge_lock.py` exports the lock path (`${XDG_STATE_HOME:-~/.local/state}/claude-setup/merge.lock`, flock). hand-merge-pr takes it around the main-moved check and `gh pr merge` only (waits up to 600 s, `MERGE_LOCK_WAIT`); route-merge-green-prs takes it non-blocking per PR around update-branch and merge, and logs "merge lock busy, next tick" when busy. The lock prevents concurrent merges and update-branch under another merger; it does not fix starvation (the train still waits for CI outside the lock while main moves), which stays open (#1317, #1334). Still open: deploy-main and the token skip.
4. Phase 2b (done in #1463: tools/hand-merge-pr --batch; stop file merge-batch/STOP), merge under a token (worker writes, manager reviews; hand-merge-pr is a protected path): `--batch TOKEN` in hand-merge-pr, steps 5-6. The token's CI is verified through the API (run head sha is B, all required checks success), never from a comment; workers cannot write the token file. Tests for each refusal (head moved, main moved outside the batch, intermediate tree mismatch).
5. Phase 3, bisect and wire-up (worker): step 7, and route-merge-green-prs uses batches when 2 or more PRs wait; the hand-run train.sh is retired.
   - Done in part (#1467): `tools/merge_batch_bisect.py` plans step 7 (pure logic: merge, send back, split in halves, give up past floor(log2 k)+1 rounds); hand-merge-pr's token check also requires `tree` (40 hex, equal to the last PR's tree). No train.sh exists in tools/ (checked with grep; tests/test_merge_train.sh tests the sweep), so nothing to retire.
   - Still open (phase 3b): route-merge-green-prs builds a batch when 2 or more PRs wait, keeps the bisect state in STATE_DIR/merge-batch/bisect.json across ticks, merges each green group with hand-merge-pr --batch, and sends a single red PR down the CI-fail path.

## Risks

- GitHub's own "require branches to be up to date" would refuse stale heads; today no branch protection and the ruleset shows no such policy (checked 2026-12-18). Phase 0b re-checks.
- Local and GitHub squash differ (renames): phase 0b tests on a real PR with a rename; the T_i check is the backstop.

- An intermediate main (after PR 1 of 3) was never tested alone. Accepted: same as bors and GitHub's merge queue; the end state is tested, and each squash stays revertable.
- A token that outlives its batch: it names M and every head, so any push to main or a PR invalidates it.
- Phase 2 changes merge-guard code: the PR is protected; only L4 approves it.
- The merge tools (hand-merge-pr, approve-pr, carry-pr-ok, merge_lock.py, build-merge-batch, deploy-main, route-merge-green-prs, rerun-network-flakes, merge_batch_tokens.py) and their tests are protected by CODEOWNERS (#1466), so the sweep cannot merge a change to them on auto-review alone.

## Sources

- https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue (merge queue: organization repos; groups PRs and tests them together)
- https://bors.tech/essay/2017/02/02/pitch/ (batch, test the combined result, bisect on failure)
- Decision 0114 (serial train), hand-merge-pr docstring (squash, step 1b).
