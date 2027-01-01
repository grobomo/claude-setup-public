# RCA: watchdog owner lookup stopped at the first uncarded key (#4888)
<!-- Index: RCA: owner lookup stopped at first uncarded key || fixed in #4888, part of #4802 -->

## Symptom
09:25 CST: 6 of 15 OLD PR alert items (PR 4073, 4093, 4153, 4199, 4257, 3960) said "owner dl-X has no card after N h (a supply failure, not a PR fault)" although another open delegate with an open card owned the same PR (e.g. #4845). Source: card #4888.

## Cause chain (5 whys)
1. The manager got worded supply-failure items for owned PRs.
2. cover() in modules/claude/office-watchdog/check-office.py returned ("nocard", ...) for them.
3. Its loop over matching delegates returned at the first key with a status, owner or not.
4. Keys are sorted by (rank, key), so an older uncarded delegate sorting first hid a later carded one.
5. The loop was written for "one delegate per PR"; several delegates per PR is common.

## Why nothing caught it
tests/test_pr_owner.sh had no case with two matching delegates where the first-sorted one has no card.

## Fix
Check every matching key: any "owns" returns ("owner", key); only when none owns, "nocard" names the oldest uncarded key (most hours). Tests cover both and a mutation (early return restored) fails both.

## Bare mentions
Rule: a bare number ("earlier cases: 4073", as in dl-0c98f15f) is not ownership. Only "PR N" or the card's "#M" count (#4877). Why: a bare number also matches unrelated counts, sizes and card numbers; a delegate that works on the PR names it. Test: "bare number mention: not owner".

## Replay
Not replayed here: the 15 live alert items are in the secretary database, which a worker clone does not read. Expected by the card's count: 6 owner, 9 nocard.

## System that prevents it
Enforced by: modules/claude/office-watchdog/tests/test_pr_owner.sh
Proof signal: owned PR alerts worded as supply failure per week: 0
