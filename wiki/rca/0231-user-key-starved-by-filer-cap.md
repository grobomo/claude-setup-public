# RCA: the filer cap starved the user's top-priority key (#4945)
<!-- Index: RCA: user key starved by the filer cap || fixed in #4945, part of #1728 -->

Found: 2027-01-01, delegate dl-0da38be9. Part of #1728.

## Symptom
Key dl-3cc413fc (comms app load, priority user, filed 13:46 CST) was not carded. Runs 13:50-14:05 failed on the GraphQL limit. The 14:10 run carded the 5 newest keys (filed 14:06-14:09) and capped both user keys (dl-3cc413fc, dl-3d6586bf).

## 5 whys
1. Why capped? The filer sorts by time, newest first, with a cap of 5 adds per run.
2. Why did newer keys win? The filer never read "priority": "user".
3. Why not? The band order (user, supply, rest) existed only in p0_step.py (#3868, #4578); the filer (#4864) was written with its own order.
4. Why did nothing catch it? Two paths hand out keys with two order rules (lesson 937); the p0_step net (#4447) acts only on old or claim-limit keys; no test ordered a user key against newer keys.
5. Why did failing runs hide it? A cap plus newest-first starves the oldest key whenever a burst of newer keys arrives.

## Fix
One function, `band_of`, in tools/delegate_ledger.py. p0_step.py and tools/file-delegate-cards both use it. A user key never counts against --max-adds. `delegate-ledger --summary` prints "user keys pending over 10 min: N" so a starved key shows up.

## System that prevents it
Enforced by: tests/test_file_delegate_cards_clock.sh
Proof signal: user keys pending over 10 min in delegate-ledger --summary, 24 h after merge: 0
Check: bash tests/test_file_delegate_cards_clock.sh

tests/test_file_delegate_cards_clock.sh: one user key older than 6 newer normal keys, cap 5: the user key is carded first. Dropping the band from the sort fails it.
