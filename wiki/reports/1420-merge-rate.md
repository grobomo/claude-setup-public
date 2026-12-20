# Report: why merges are 1/h, target 10/h (#1723)
<!-- Index: Merge rate report 2026-12-20 || supply vs merge path, 24 h, part of #1420 -->

Question (part of #1420, from the dry run in [1420-acceptance-dry-run](1420-acceptance-dry-run.md) item 2): the sample said `merges_h 1`, `since_merge 48` against targets >= 10 and <= 30. Is the limit supply (few PRs) or the merge path (green PRs waiting)? Data taken 2026-12-20 15:38 UTC from a worker account (claude4), read only.

## Short answer

The "1/h" is one bad hour, not the rate. Over 24 h merges averaged 7.4/h (178 PRs). The limit is both, in turn: for about 12 h (hours 11 to 22 ago) PRs piled up to 45 open, so the merge path was the limit; since then the pile drained to 6 and supply is the limit (about 8.8 PRs/h are opened, so even a perfect merge path gives under 10/h).

## Evidence

All counts: `gh pr list --state all --limit 400 --json number,createdAt,mergedAt,closedAt,state,reviewDecision,labels` (400 PRs cover 24 h), saved with [tools/keep-output](../../tools/keep-output): `$STATE_DIR/kept-output/20261220-093828-Y8XBJU.txt` (a first try with `statusCheckRollup` got "HTTP 504": `20261220-093812-Vju3VW.txt`). Main side: `git log origin/main --since='24 hours ago' --format=%cI` gave 188 commits (PR merges plus direct manager commits, so a little above the gh count). Hour 0 is the last 60 min.

PRs per hour, newest first. "open" = open at that hour mark.

```
h ago  new  merged  open
 0      1     1      0
 1      5     5      6
 2      9     9      6
 3      7     5      6
 4     11     9      4
 5     12    12      3
 6     12    15      3
 7      6     4      7
 8     10     7     11
 9      8    15      8
10      9    14     18
11     11     8     27
12     15     5     30
13      5     3     26
14      8     6     27
15      5    13     30
16      9     8     38
17      8     8     39
18      9     5     43
19     11     4     45
20     14     7     44
21     10     4     43
22      6     4     41
23      9     7     41
sum   210   178
```

- Opened 210 (8.8/h), merged 178 (7.4/h). Hours with merged >= 10: 5 of 24. The hour at 1 merge (hour 0 and the dry-run hour) is in the tail of a drain: open fell to 0-6.
- Created-to-merged time (178 merged): median 59 min, p95 34 h, mean 6.6 h. The tail is PRs that sat in the 45-deep pile (hours 19 to 12 ago).
- Merged by branch owner (200 newest merged, last 24 h): claude2 39, claude3 36, claude4 27, claude5 25, claude6 17, manager 2, other 4. About 30 per worker per day, 1.2 PRs/h each.

### Right now: green PRs waiting

`gh pr list --state open --json ...mergeStateStatus,statusCheckRollup`: 6 open, all `MERGEABLE` and `CLEAN`, opened 11:03 to 11:58 UTC (3.5 to 4.5 h old). Checks: 5 are SUCCESS or SKIPPED only; #1483 has one FAILURE. No PR is a draft. #1475 is a manager branch (needs the manager OK review, [pipeline-rebuild-1420](../plans/pipeline-rebuild-1420.md) step 5). So up to 5 green PRs wait hours while main still moves (last main commit 09:30 -06:00, 8 min before the sample): the merge path is slow for these, but it is not stopped. I could not read the live router or merge logs (the manager's home is mode 700), so the reason each waits is not proven here.

## Is 10/h reachable?

- Workers: 7 slots, 6 seen merging. 6 x 1.2 = 7.4/h. 7 workers at the same rate: 8.6/h. 10/h needs 1.43 PRs/h per worker, i.e. a card cycle of 42 min, 20% faster than today (about 50 min).
- Supply: 8.8 opened/h. Merges cannot exceed opens in the long run, so the target needs both more PRs (cards that become PRs, not only queued cards) and a flat queue.
- Not every card makes one PR: some are research or flags (like this one), so cards started/h must be above 10.

## Bottleneck

1. Hours 22 to 12 ago: merge path. Opens (100 in 11 h, 9.1/h) beat merges (67, 6.1/h); the pile peaked at 45 and stayed above 26 for 12 h. Merge rate then was bound by the serial sweep plus refresh and CI, which [pipeline-rebuild-1420](../plans/pipeline-rebuild-1420.md) says landed 0 of 69 batches (line 22).
2. Hours 10 to 0 ago: the pile drained (27 to 0) with merges of 8 to 15/h, then supply fell (new 5 to 9/h). The 1/h hour is the end of the drain.
3. The 10/h target is above both the observed supply and the per-worker rate.

## Proposed target and follow-up cards

Target: keep the targets but measure on the right window. Proposed: `merges_h` >= 8 as a 4 h average (not a single hour), `open_prs` <= 15 and `since_merge` <= 30 unchanged; raise merges_h to 10 only after the items below. Reason: one hour is noisy (the table runs 1, 5, 9, 5, 9, 12, 15 in hours 0 to 6 ago).

Follow-up cards (files each would touch):

1. Make the flow check use a 4 h average for merges_h: `tools/check-manager-off-acceptance`, `tools/flow-line`, tests for both.
2. Log why each green PR waits (reason per PR per sweep tick): the sweep logging in A1 of the plan, `tools/route-merge-green-prs`, `tools/merge_batch_sweep.py`. Proves where the 3.5 to 4.5 h waits come from.
3. Raise supply: start cards so that every idle worker has a card with a PR (`tools/route-cards-to-workers`), and count cards-with-PR started per hour in `tools/flow-line`.
4. Cut worker cycle time (about 50 min to 42): look at CI wait in `tools/measure-ci-per-merge` and `tools/measure-merge-wait`; no file change before measuring.
5. Rerun this report from the manager account (live `flow.jsonl`, router log) after A2 is live: same query, same table.

## Limits

Worker view only: no router or sweep logs, no `flow.jsonl`. "Approved and green" is read from `mergeStateStatus` and checks, not from the review comments. Per-hour "open" is rebuilt from created and closed times, so a PR closed unmerged counts as open until closed.
