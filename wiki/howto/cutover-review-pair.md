# How to cut over the review pair (#2184)
<!-- Index: Cut over the review pair || shadow gate, flip, switch back, canary, clean days, deletion list (part of #1728) -->

Pair 2 (review and OK, and merges): the manager's tier S review gives way to the hub reviewer, and `tools/route-merge-green-prs` reads hub verdicts. Plan: wiki/plans/rebuild-phase-5.md (Design, Pair 2). Template: wiki/howto/cutover-builds-pair.md. Retire list: wiki/plans/retire-list-phase5-pair2.md. Commands marked LIVE need the real hub or GitHub and are not run in docs; the others ran on a throwaway state dir.

Who runs it: the manager account that owns the state dir. No root, so no sudo plan.

```
T=$(mktemp -d)
export STATE=$T
```

## 1. Shadow: switch on

```
tools/cutover get review
tools/cutover review shadow
```

Real output: `old`, then `review shadow (spool)`. In `shadow` nothing is written to GitHub; the reviewer runs at most 10 a day and only on tier S PRs. Check: `tools/cutover get review` prints `shadow`.

## 2. The gate (all must hold)

```
tools/shadow-report review < FILE
```

FILE is the hub ledger JSON (LIVE: `GET /journal?task=shadow-review`). Real output on an empty ledger (exit 1):

```
shadow review: 0 items
  match    0
  ...
gate: FAIL (only 0 of 20 items;
  less than 72 h of shadow, floor
  from the runbook)
```

Flip only when all are true:

- 0 `unsafe` (a hard stop, no percentage).
- At least 85% `match`.
- Every `differs` item is listed and read.
- At least 20 compared items or 72 h of shadow (the plan's Pair 2 floor).
- 0 `missing` and 0 `invalid` over the last 24 h.
- The manager has read the report on #1728.

The printed gate line checks the 85% bar and the 72 h floor (the pair's runbook defaults, #3856); the `differs` items and the #1728 read are still yours. Also run `tools/route-merge-green-prs --dry-run` (LIVE); it only prints decisions.

## 3. Flip to new

```
tools/cutover review new
tools/cutover get review
```

Real output: `review new (spool)`, then `new`. `(spool)` means no hub socket: the line waits in the spool. LIVE: set `CUTOVER_HUB_SOCKET`. The switch file is written first, so a down hub never blocks the flip. Check: from the next sweep tick, `tools/route-merge-green-prs` merges only on a hub verdict `ok` for the current head sha plus the other gates, and `wake-idle-claude.sh` no longer wakes the manager for worker PR reviews.

## 4. Live canary

A no-op PR to a test branch (docs-only, one line):

1. Open it; CI starts; the hub gets a reviewer task.
2. Within 60 min a verdict `ok` appears and the mirrored "Manager: OK" review is posted.
3. The sweep merges it when checks are green (check the sweep log line, LIVE).
4. Push a second commit to a new PR and confirm the old verdict does not merge it (new head sha).

If any step fails, switch back (step 5).

## 5. Switch back (rollback)

```
tools/cutover review old
tools/cutover get review
```

Real output: `review old (spool)`, then `old`. Check: within one tick the sweep reads the review comment again and the wake script wakes the manager for reviews. No data is lost. Break-glass: `tools/hand-merge-pr` stays.

## 6. Clean days

```
tools/phase5-measure --clean review
```

Real output with no events (exit 1): `phase5-measure: no events file ... (run tools/phase5-export-events)`. Run `tools/phase5-export-events` first (LIVE). Exit 0 and `DONE` mean 3 clean days in a row. A dirty day resets the count. Metric: OK-to-merged p95 under 60 min (`tools/phase5-measure --targets`).

## 7. After 3 clean days: deletion list

Do nothing here. Full list and checks: wiki/plans/retire-list-phase5-pair2.md (plan step 13). In short, two PRs:

- Wake: delete `review_wait()`, the `is-new review` test and its `else`, and the "Review queue" message in `modules/claude/continuous-work/wake-idle-claude.sh`; edit the folder README.
- Merger: delete the `old` cases of `review_word()` in `tools/route-merge-green-prs` (own PR, protected path).

Kept: `tools/review-worker-pr` (self-merge-pr and the router use it), `tools/run-deep-review*` (release tool), the sweep timer, the `.ok` code, `guard-manager-ok.py`, `guard-protected-merge.py`, `deny-pipeline-actions.py`, `tools/approve-pr`, `tools/hand-merge-pr`. Last step: `tools/cutover review retired`.

## Live-only summary

- The ledger JSON, `--dry-run`, the canary PR and the sweep log need the live hub and GitHub.
- The journal entry needs `CUTOVER_HUB_SOCKET`.
