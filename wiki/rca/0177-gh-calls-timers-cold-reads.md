# RCA: Timers' GitHub calls used up the GraphQL budget (#4746)
<!-- Index: RCA: Timers' GitHub calls used up the GraphQL budget || #4746 -->

## Symptom
Timers called board sync-now (402 an hour) and cards-json (783 an hour, 12 callers); the gh wrapper then blocked GraphQL and the app's issue details, chat and /api/assign (25 s) failed

## Timeline
In the hour to 22:09 on 2026-12-31 calls.tsv logged board sync-now 402 times (377 from the wake and merge-sweep timers, 25 from wake-idle-claude.sh) and board cards-json 783 times across 12 callers (p0-support 155, state-mismatch 104, check-queued-cards 89, dispatch-queued-cards 76, assignments-board 47, others). The gh wrapper then blocked all GraphQL: issue details and chat failed, /api/assign took 24.96 s.

## Cause chain (5 whys)
1. The app's GraphQL calls were refused. 2. The wrapper blocked GraphQL after the budget ran low. 3. Timers spent it on reads whose answer had not changed. 4. The wake and merge-sweep timers ran sync-now on every tick where the snapshot was stale (and again after a failed list), and every reader asked `board cards-json` for a cold copy, because the copy's 30 s age limit is shorter than the readers' tick. 5. No reader knew the others had just read the same data; nothing counted calls per caller against a budget.

## Why tests missed it
Each test used a fake board and counted nothing over time; no test ran a reader twice and asserted zero gh calls the second time.

## Why nobody noticed sooner (missing alarm?)
calls.tsv records every call, but nothing compares an hour's calls per caller with the budget before the wrapper blocks. The pain `storm` kind exists; no sensor covers this row yet (tests/pain/uncovered.d/0177).

## Fix
#4746: tools/cards-json-cached prints the cards list from the shared copy (cards-v2.json) while it is under 300 s old and no board write made it stale, else runs board cards-json; dispatch-queued-cards, check-queued-cards, assignments-board and the state-mismatch producer use it. modules/claude/continuous-work/sync_now_gate.py runs board sync-now only when the task lines, the P0 file or the running routes changed, or the last good run is over 30 min old, and not at all while gh is rate-limit blocked; run-merge-sweep.sh and wake-idle-claude.sh call it. tools/board is not changed (#4705 edits it). The manager removes the stopgap drop-in stopgap-graphql-6min.conf afterwards.

## Prevention
tests/test_cards_json_cache_readers.sh: a reader run twice makes zero board calls the second time; sync-now runs once for unchanged inputs. Follow-ups: move the cache-age rule into tools/board after #4705 (one place); wrapper blocks only the empty counter (lessons 792, 3560); a sensor for calls per caller per hour.
