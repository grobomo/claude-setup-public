# RCA: split runs starved standby workers (#4523)
<!-- Index: RCA: split runs starve standby workers || fixed in #4523, part of #1728 -->

Found: 2026-12-27, planner draft dl-ba5b5e68. Part of #1728 (user chat: "is 1728 just having the same problem over and over with workers sitting idle?").

## Symptom
14 splits of #1728 (06:08-09:46) made 27 cards for 109 asked while 34 step keys sat free (#4303, part of #4156). Router log: "the last split found nothing" 146 times in 30000 lines.

## 5 whys
1. Why 27 cards for 109 asked? A split run claimed at most 3 step keys (default P0_STEP_KEYS_MAX 3) while k was 7-9.
2. Why did a run with keys still make few cards? One split lost all 3 keys to "skipped on overlap; claim given back" and made 1 card.
3. Why did the next split not make up the rest? split_backoff waited ROUTE_SPLIT_FLOOR_S (900 s) even when p0_free_key() had a key.
4. Why was the wait written so? #3737 meant "a free key ends the back-off", but kept the floor to avoid splitting every tick on a busy main; it did not separate "found nothing" from "found something, more is free".
5. Why was it never caught? Tests proved the floor, not the supply: no test asked how many keys a run claims for a large k, and no meter showed free keys next to idle workers.

## Options
A: raise the env default (still a fixed number, drifts from k). B: N = MAX that the router passes, env only a lower cap (chosen). C: decision 0249 option a (one key per standby worker per tick, no split run): own card.

## Fix
- tools/route-start: N = MAX of --split CARD MAX (the router's k, already capped by ROUTE_CARD_CAP); P0_STEP_KEYS_MAX is an optional lower cap, a bad value no cap. Held keys (open card/PR overlap, #4247) were already not offered by the picker.
- tools/route-cards-to-workers split_backoff: a free step key ends the wait on the next tick. The floor and ROUTE_SPLIT_BACKOFF_S stay for no free key and for a failed Plan read (#2489).
- tools/worker-alarm: LOW-SUPPLY shows "free step keys N, split cards last hour M".
- Tests: tests/test_split_fill_batch.sh, tests/test_worker_alarm_free_keys.sh.

## Open
Load gate (243 "local busy: load high" lines on 2 CPUs) still limits splits: option C above.
