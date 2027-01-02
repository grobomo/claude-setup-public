# RCA: the planner user lane retried the same failing keys forever (#4865)
<!-- Index: RCA: planner user lane poison pill || fixed in #4865, part of #1728 -->

Found: 2027-01-01, card #4865 (dl-674b53bb). Evidence is the card text (planner logs of 07:26-10:53 CST); I could not read the live logs from a worker clone.

## Symptom
- 9 lane runs, 8 logged "lane draft failed"; since 09:06 the same 3 user keys (dl-33c0aa1b, dl-872947ba, dl-ac067702) were picked every run and none got a card.
- The log line cut the error at 120 chars, so the cause (timeout or other) was never seen.

## 5 whys
1. Why no cards? The one lane draft for all 3 keys failed, so no item came back.
2. Why did it fail again next run? The failure changed no state: same keys, same order (oldest first).
3. Why no other keys? `lane_rows` takes the oldest 3 and nothing marks a key as bad (poison pill).
4. Why one failure sinks all? One `claude -p` call held 3 keys and one time budget.
5. Why did nothing alarm? No failure count, no dead letter (decision 0340), no "0 cards" signal.

## Fix (#4865)
- One draft per key, each with its own budget.
- Full error logged: type, budget, stderr tail (planner-lane-errors.jsonl).
- 2 failed drafts of a key: dead letter row in the ledger; the lane skips dead keys.
- 0 lane items in 3 runs in a row: a pain row in planner-pains.jsonl.
- A key that failed once retries even when the feed input is unchanged (else the same-input block stops the 2nd try).

## Not done
- A dead key with a full spec is left to tools/file-delegate-cards; requeue with `--requeue KEY`.
- Counter is not reset when the lane empties without a run; it resets on the next lane run that posts.

## System that prevents it
Enforced by: tests/runner/test_planner_user_lane.py
Proof signal: user-lane failed runs per 24 h: under 2
Check: manual no command measures this signal yet, a person reads it
