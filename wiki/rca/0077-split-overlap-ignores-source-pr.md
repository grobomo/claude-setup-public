# RCA 0077: split overlap check did not know the PR a split replaces
<!-- Index: RCA 0077: split overlap ignores source PR || a split of PR 3583 was skipped for overlapping PR 3583, and the hold read key "PR" (#4228, #1728) -->

## Symptom
The router printed "overlap with an open PR, skipped: PR 3583 part A" with every hit on "(PR 3583)": the split of a PR was blocked by the PR it was meant to replace. The planner hold then read "PR" as the draft key, so the real draft key was never held.

## 5 whys
1. Why skipped? The overlap check compares each item's files with every open PR, and the source PR touches the same files.
2. Why was the source PR counted? A split item had no way to name the PR it replaces.
3. Why key "PR"? collect-planner-feeds SPLIT_RX took the first word after "skipped: ", which is the item title, not the key.
4. Why no one noticed? Tests used a title that was the key itself (dl-aaaa0009), so title and key never differed.
5. Why did the system allow it? The skip line carried no key, so the two programs agreed only by accident.

## Fix
tools/route-cards-to-workers: an item may carry the integer replaces_pr; that PR is left out of the overlap check for that item, and is closed once every item of the split is filed (not when any item is skipped or refused). The skip line ends in "[draft KEY]" from the item's Why line. modules/runner/collect-planner-feeds: split_prs reads that tail; old lines without it still work. Tests: tests/test_route_split_replaces_pr.sh, tests/runner/test_collect_planner_feeds_split_key.py.

## Open
The planner prompt must be told to set replaces_pr (follow-up). A close failure only warns; the PR stays open.
