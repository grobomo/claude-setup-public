# RCA: items 9576 and 9950 deferred as covered by dl-60105cf2 and dl-fcb15...
<!-- Index: RCA: items 9576 and 9950 deferred as covered by dl-60105cf2 and dl-fcb15... || #4641 -->

## Symptom
items 9576 and 9950 deferred as covered by dl-60105cf2 and dl-fcb15d8c; at 10:16 CST dl-60105cf2 was place 83 of 106 in the free list with no card

## Timeline
- Items 9576 and 9950 were closed with `secretary defer`, each noting it was covered by a dl- key.
- 10:16 CST: dl-60105cf2 was place 83 of 106 in the p0_step free list, still with no card. Nothing would run it soon.

## Cause chain (5 whys)
1. Why was the work lost from view? The deferral cited a key that had no card and sat far back in the queue.
2. Why was that accepted? `secretary` only checked (#4629) that the key exists in delegate.jsonl, not whether it would ever run.
3. Why? A key's existence looked like proof of cover; its place in the free order was not visible to the closer.
4. Why not visible? p0_step prints the free order, but no closing tool asked it.
5. Why no rule? "Deferred as covered" was never defined as "covered by something that will run".

## Why tests missed it
tests/test_secretary_note_keys.py (#4629) tests only the key's existence.

## Why nobody noticed sooner (missing alarm?)
No alarm: the deferral closes the item, so nothing shows it as open.

## Fix
`secretary defer` and `done` call `defer_key_band` (tools/secretary): a dl- key in the note with no card title, outside the user and supply bands of the free order, is refused with its place (e.g. `place 83 of 106`). `wait-ok: REASON` in the note allows it. It runs `p0_step.py free` read only (override: SECRETARY_FREE_CMD) and fails open when the feed, free list or card titles are unreadable. Cards are matched by title, open or closed, so a closed card counts as carded.

## Prevention
tests/test_secretary_defer_key_band.sh (rest key refused for defer and done; supply, user, carded and wait-ok pass); mutation: skipping the call is CAUGHT by tools/run-mutation. Proof signal: a defer note citing an uncarded rest key exits 2.
