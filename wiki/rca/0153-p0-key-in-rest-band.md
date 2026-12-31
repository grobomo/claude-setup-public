# RCA 0153: a P0 delegate key sat in the rest band
<!-- Index: RCA 0153 P0 key in rest band || dl-a3e5e1d5, #4633 -->
Topics: workers

## Symptom
dl-a3e5e1d5 (finish PR 4045 of #4519, a P0 card) had no `p0-support:` tag. It sat unclaimed 5 h at place 76 of 80.

## Cause chain (5 whys)
1. Why unclaimed? It was in the rest band, behind 75 keys.
2. Why the rest band? `supply_key` (collect-planner-feeds) matched only SUPPLY_WORDS, e.g. `p0-support:`.
3. Why that tag? Decision 0321 chose a word list as a cheap heuristic.
4. Why was the tag missing? The manager types it by hand; nothing checks it.
5. Why did nothing flag it? No signal counts supply keys waiting long, so only the age of the whole queue showed.

## Fix
Decision 0326: the band also follows facts in the text (`p0-of-N`, `P0 of #N`, `P0 card #N`). Test: tests/test_delegate_p0_band.sh.
Open: a scorecard line for supply keys unclaimed over 1 h (follow-up card).
