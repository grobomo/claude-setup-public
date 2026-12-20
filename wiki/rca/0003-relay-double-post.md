# 0003: one reply posted twice
<!-- Index: RCA 0003: one reply posted twice -->

Found: 2026-12-10 CST, by me reading #68 (same comment at
00:17:13 and 00:17:14 UTC). Seen by the user on the issue.

## Symptom
One queued reply (outbox row 347) appeared twice on #68.
The row had `tries=2` but one `sent_at`.

## Timeline
- relay() had no lock since it was written.
- 2026-12-10: duplicate on #68; fixed the same day.

## Cause chain (5 whys)
1. Why two comments? Two `secretary relay` runs posted it.
2. Why two runs? The 2-min timer (run-secretary.sh) and my
   manual `tools/secretary relay` overlapped.
3. Why did both post? Each SELECTs unsent rows, then posts,
   then marks sent. Both read the row before either marked it.
4. Why no guard? relay() assumed one caller at a time.
5. Why that assumption? The manual call was added to the
   reply routine later; nobody re-checked concurrency.

## Why tests missed it
Relay tests ran one relay at a time only.

## Why nobody noticed sooner
Overlap needs a slow post inside a 1 s window; rare.

## Fix
`fcntl.flock` on `<db>.relay.lock` around relay()
(tools/secretary). The kernel frees it if the process dies.
Test R1 in tests/test_secretary.sh: two relays with a slow
fake post -> one post. Without the lock R1 fails (mutation
run on a copy).

## Prevention
- Done: R1 pins it.
- Done: lesson "a read-then-write job needs a lock".
