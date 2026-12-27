# Plan: merge throughput -- approved PRs wait hours for the one refresh slot (#1449)
<!-- Index: Merge throughput (#1449) || options for the one refresh slot: measure, batch train, merge queue spike -->

Status: draft 2026-12-18, fresh-subagent review below. Sub-cards proposed in the PR (workers cannot file cards). Builds on wiki/plans/batch-merge-train.md (#1342) and decision 0114; does not supersede them.

## Problem

Manager data, 2026-12-18 15:40 CST: 30 PRs merged, about 60 open PRs have a manager .ok. The merge sweep (tools/route-merge-green-prs) refreshes one behind PR at a time (#1357, `slot_holder`). Each merge makes every other PR behind again (our own #1281 guard: `behind_main` via compare behind_by), so behind PRs merge at most one per slot cycle. claude-work.log: "waits for the refresh slot" 90 times for one PR; the office watchdog raises "OLD PR ... 12 h" (PRs 1077, 1079, 1041).

Facts checked on this machine, 2026-12-18:
- Repo owner type `User`, visibility public (`gh api repos/R -q .owner.type`).
- Ruleset protect-main has only `deletion` and `non_fast_forward` rules: GitHub itself requires no up-to-date branch and no status checks. The "up to date" rule is ours (#1281).
- local-tests runs take 1.5-8 min (last 20 runs, `gh run list -w local-tests`). The slot frees only when every check on the PR finished (`pending()` looks at every check in statusCheckRollup, not only the gates), so the slowest workflow sets the cycle.

## Slot cycle today

```
merge PR A -> B,C,D behind
tick: B takes slot, update-branch
B's CI runs (all workflows)
tick: B green -> merge B
  -> C,D behind again
```

Throughput = 1 PR per (slowest CI on the PR + the refresh step). 60 PRs at 10-15 min = 10-15 h.

## Options

1. GitHub merge queue. Groups queued PRs, tests them on a temp `gh-readonly-queue/...` branch, merges the group. Needs: a ruleset "Require merge queue" plus required status checks, and every required workflow listening on `merge_group` (else the queue waits forever). Fit here: unknown. Decision 0114 says organization repos only; the two docs pages read on 2026-12-18 (merge queue, protected branches) state no eligibility at all, so this is unverified. P3 settles it on a throwaway user-owned repo. If only organizations qualify, a free organization would be needed, and a transfer changes the repo URL, tokens, Pages, the board links and every clone: a user decision, not a worker one. Our router merge gates (manager .ok, auto-review, send-backs) would also have to move to "add to queue" instead of `gh pr merge`.
2. Batch train (bors-style). Squash k approved PRs onto main in a temp branch, run CI once, merge all k if green, bisect if red. Designed in wiki/plans/batch-merge-train.md phases 0b-3. Keeps the #1281 rule (the end tree is tested). Cost: one CI run per k PRs. Work: medium, touches hand-merge-pr (protected).
3. Drop "up to date" when files do not overlap. Decision 0114 option (c) rejected it: misses cross-file breaks (a renamed function, a test that now fails). Also local-tests runs on pull_request only, so there is no post-merge check on main to catch the break today. Rejected again unless the batch train fails.
4. Raise the slot from 1 to N. N refreshes run CI in parallel, but only the first to finish can merge; the merge makes the other N-1 behind again and their runs are wasted (N times the CI, same merge rate). Useful only inside option 2 (several batches in flight) or with option 3. Rejected alone.
5. (new) Wait only for named gate checks. Today both the sweep (`pending()`) and the merge gate (tools/self-merge-pr `gate_ci()`) wait for every check on the head, so the slowest workflow sets the slot cycle. A named gate list would shorten it, but it changes the merge gate: a red non-gate check would no longer block a merge. Needs a decision record and data first (which workflows run on PRs, how long each takes). Deferred to after P1's measurement.

## Community advice (community opinion, not official docs)

- Reddit: asked via broker (queries in the PR). Not read yet.
- Stack Overflow / Server Fault: not reached from this worker run; a fix run adds them when the router posts the broker summary.
- "merge queue github": known projects are bors-ng (retired by its authors in favour of GitHub's merge queue), Mergify and Kodiak (hosted apps: rule 6 review, and they need app tokens on the repo; out for this repo for that reason), GitLab merge trains (other host). Source for bors: the essay below.

## Choice

1. Now: measure (P1): per-merge slot cycle and per-workflow duration on PRs, for a day.
2. Then: option 2, the batch train, as already planned (phases 0b-3 in batch-merge-train.md). This is the real fix: k PRs per CI run.
3. Settle option 1: test "Require merge queue" on a throwaway user-owned repo; if it works, plan it here; if it needs an org, ask the user once about a move. If adopted, the merge queue replaces phases 2b-3 of the train, so ask before phase 2b starts.
4. Options 3 and 4: rejected (reasons above).

Why: option 5 changes a safety gate and its gain is unknown, so data first; option 2 is the only path that raises throughput above one PR per CI run without an org move; option 1 is the standard tool but needs the user.

## Phases

- P1 (worker, #1449-a): log "slot cycle N min" (slot take to merge) per PR in the sweep, plus a small report tool listing per-workflow PR run durations (gh run list). No gate change. Tests: fake gh and a fixed clock -> the log line shows the right minutes; mutation: drop the line, test fails.
- P1b (manager, after a day): if one non-gate workflow sets the cycle, write the gate-list decision record (option 5) and file its card; cover both `slot_holder` and `manager_pr`, which use `pending()`.
- P2 (manager, #1449-b): run batch-merge-train phase 0b (spike) and file its phase 1 card.
- P3 (manager, #1449-c): spike on a throwaway user-owned repo: can a ruleset "Require merge queue" be set? Then a decision record, and a user question only if an org move is needed.
- P4 (after a day of P1 data): if median slot cycle is still over 10 min, start batch-train phase 1.

## Tests (whole plan)

- After P1: count "waits for the refresh slot" lines per PR per day in claude-work.log; target under 10 for the worst PR.
- Watchdog "OLD PR ... 12 h" alerts: target zero for a week.
- No red main: local-tests on main stays green (a manual run per day until a push trigger exists).

## Review (fresh subagent)

2026-12-18: found option 5 wrong as first written (self-merge-pr `gate_ci()` also waits for all checks, so there is no gate subset); fixed above. Asked for a per-workflow duration list first (now P1).

## Sources

- https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue ("You must use the merge_group event"; queue waits for required checks; no eligibility stated)
- https://docs.github.com/en/actions/writing-workflows/choosing-when-your-workflow-runs/events-that-trigger-workflows#merge_group
- https://bors.tech/essay/2017/02/02/pitch/ (batch and bisect)
- Decision 0114, wiki/plans/batch-merge-train.md, #1357, #1430, #1444, #1287, #1281.

Note (decision 0247): this formula has no wait for the 15 min clock; the merge step does not wait for a 15 min tick.
