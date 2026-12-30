# RCA: test_run_secretary M3 used a fixed sleep before TERM (#4330)
<!-- Index: RCA: secretary test M3 fixed sleep || #4330, part of #1728 -->
Topics: testing

## Symptom
On 2026-12-30 at 03:55 (swap 435 of 512 MB) "FAIL M3 TERM during L2 capped" failed, then passed alone 16 min later.

## Cause chain (5 whys)
1. M3 failed because the TERM hit a step before L2 capped. The log line then named relay, qa-close or L2 pending, not L2 capped.
2. Why: the test did `sleep 1; kill -TERM $p`, a guess that the pass reaches L2 capped within 1 s.
3. Why the guess broke: the earlier steps are python starts; under swap each takes longer than it did when the test was written.
4. Why nothing showed it: on an idle host the guess holds, so every run passed.
5. Why no test covered it: no case slowed the earlier steps.

## Fix
- The fake L2 capped step touches a marker file (F_CAPPED_MARK) when it starts; M3 waits for it (at most 20 s) before TERM. On timeout it prints "L2 capped never started" and the case fails.
- New case M3b: collect, relay, qa-close and L2 pending each slowed 2 s.
- Mutation: tools/run-mutation put `sleep 1` back in place of the wait; M3b failed.
- Only the test changed, not the secretary.
