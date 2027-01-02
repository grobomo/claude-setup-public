# RCA: a delegate key whose last filer row is "retry" sat 17 h unfiled (#5408)
<!-- Index: RCA: delegate key with a last "retry" row sat unfiled || #5408, part of #1728 -->

Found: 2027-01-02, planner draft dl-7be83b86. Part of #1728. Gap left by #4980 step 5.

## Symptom
Two keys had a "retry" row (reason "API rate limit already exceeded") as their newest row at 2027-01-01 15:55 and nothing after it until a hand re-queue 17 h later. SESSION FACTS kept saying "nothing pending".

## What main does now (checked with a fixture, tests/test_delegate_retry_pending.sh)
- tools/delegate_ledger.py:142-146: a retry row whose reason is a limit adds no try, so the key stays plain "pending" (line 186); a failed try counts (pending retry N).
- tools/file-delegate-cards:190 files "pending" and "pending retry" keys; the wait is min(3600 s, 60 s * 2^tries) (line 112).
- tools/delegate-ledger:60-75: both states are in the "late" list, so the summary shows the age and OVER 60.
A fixture with a retry row 20 h old shows "oldest pending 1210 min ... OVER 60" and is filed on the next run. So #4980 already closed the gap for a key younger than the 24 h age bound; no code change was needed for steps 2 and 3.

## 5 whys
1. Why was the key not filed? The live filer and ledger then still ran the pre-#4980 logic: a limit retry row counted as a try and the key waited or was treated as done (not checked on the live host: no access).
2. Why no alarm? The same old ledger; "nothing pending" was true for it.
3. Why did #4980 step 5 not help? It re-queued "dead" keys only (tools/file-delegate-cards:180), never a key whose newest row is "retry"; but the new ledger rule makes such a key pending without a re-queue.
4. Why was it not seen? No test held a retry-limit row as the newest row.
5. Why open risk remains: the age bound (--max-age-h, tools/file-delegate-cards:196) counts from the key's FIRST row, so a key the filer itself postponed can age out to the planner. It is counted in the "older than 24 h" part of the summary, not in the 60 min alarm. Not changed here: a decision for the manager (count from the last retry row?).

## Fix
Fixture test for both states with a mutation for each rule (test_delegate_retry_pending.sh). Mutations: the ledger counting a limit retry as a try; the filer skipping "pending": both caught.
