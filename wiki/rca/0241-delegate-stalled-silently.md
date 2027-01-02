# RCA: Delegated work stalled: 12 dead, oldest pending 1437 min, workers idle
<!-- Index: RCA: Delegated work stalled: 12 dead, oldest pending 1437 min, workers idle || #4980 -->

## Symptom
Delegated work stalled: 12 dead, oldest pending 1437 min, workers idle 50 min while a P0 key sat uncarded (#4980)

## Timeline
16:18 CST the user asks why all workers are idle. 16:25 `delegate-ledger --summary`: 12 dead, oldest pending 1437 min, 73 keys older than 24 h, backlog 592. Today 230 keys filed, 103 carded. A router P0 fix key sat uncarded 50 min while 3 workers idled (15:29-16:19).

1. The 5 min filer adds at most 5 cards a run, and during a GraphQL limit its reads and adds fail.
2. More keys were filed than the pipe carries, and `tools/delegate` never pushed back.
3. "Filed" passed for "done": nothing followed a key past carding (started, PR, merged) and nothing raised an alarm on a missed stage.
4. A limit error counted as a try (backoff, dead after 5), so one long limit killed keys for good.
5. One unlogged caller used the shared API budget; the pipe has no reserved budget (open, not fixed here).

Tests fed the filer working boards. No test covered a limit error, a full pipe or a stage deadline.

The OVER 60 line in SESSION FACTS is only shown; only the pending stage had an alarm, and keys over 24 h went to the planner without one.

- `tools/delegate_ledger.py`: funnel stages (filed, carded, started, merged) and deadlines: user/P0 carded 15 min, started 30 min, merged 4 h; other keys carded 24 h. `delegate-ledger --missed` lists misses; `--summary` shows stage counts. The clock job `check-delegate-late` raises one pain per key and stage.
- `tools/delegate`: a non-user key is held (row `held`, left to the planner) while fresh full-spec pending is over 40 or the oldest is over 60 min; user keys always pass.
- `tools/file-delegate-cards`: a limit error stops the run with no try counted; keys that died of a limit are re-queued each run. The 5 min job is the retry as soon as the block ends.
- Not done: a reserved API budget for the filer (why 5); "PR open" is not its own stage (the board copy has no PR field; In progress counts as started).

Fixture tests in tests/test_delegate_funnel.sh, one per deadline, the hold and the limit skip, each with a mutation that fails it.

## System that prevents it
Enforced by: tests/test_delegate_funnel.sh, modules/clock/user-jobs-fast.d/check-delegate-late
Proof signal: full-spec pending under 40 and oldest fresh pending under 60 min, 24 h after deploy (SESSION FACTS)
Check: bash tests/test_delegate_funnel.sh
