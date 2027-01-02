# RCA: the planner full-spec fast path fired on 0 delegates (#4759)
<!-- Index: RCA: planner fast path on 0 delegates || fixed in #4759, part of #1728 -->

Found: 2026-12-31 02:07 CST, planner draft dl-07839430. Part of #1728, follow-up of #4434. Numbers are from the card; no live rows were readable from a worker clone.

## Symptom
- 192 open delegates with no card; 108 start "Plan:"; spec_item() of start-planner-run accepts 0 of them.
- Labels in those rows: "Step 1:" 1, "Steps: 1." 2, "Files:" 7, "Done when:" 53.
- Workers idle as p0-standby/none-startable over 3 h: claude5 116m, claude4 51m, claude2 21m, claude3 19m.
- Since PR 3981 merged (21:04): 19 ticks, 11 dl keys posted in 4.7 h, against 39 delegates filed in 5 h.

## 5 whys
1. Why did the fast path post nothing? spec_item() needs a "Plan:" start plus "Step N:", "Files:" and "Done when:". Real rows have a "Plan:" and maybe "Done when:", but not all four.
2. Why did rows lack them? tools/delegate took any text of two or more words. The manager wrote what it thought a spec was; nothing told it the exact shape.
3. Why did the replay test pass? It built every delegate from one synthetic SPEC string ("each a full spec"). No real row was sampled, so it tested the parser against its own input.
4. Why did nothing count fast-path posts? Tick rows had keys but not which came from the fast path, so 0 fast-path posts looked like a normal day.
5. Why could producer and consumer drift? The rule lived only in the consumer (start-planner-run); the producer had no copy to check against.

## Fix
- modules/runner/delegate_spec.py: one parser, imported by start-planner-run and tools/delegate. It also accepts a leading "p0-support:NAME " tag.
- tools/delegate refuses (exit 2, no row) a text the parser rejects, names the missing parts and prints a template. --draft lets a non-spec ask through and marks the row "draft": true.
- Tick rows carry "spec": N; planner-facts.py shows "fast path N of M keys 24h".
- The replay test reads a fixture in the real row shape (tests/runner/fixtures/delegate-rows.jsonl) and checks that each real old-format row is rejected and a completed one is accepted; one inline full-spec row (the only made-up text) must parse, so the test fails when 0 rows parse. The fixture is 7 real delegate.jsonl rows from one kept run (sha256 5c5d6f92...0dd32a), home paths set to /home/USER; all 6 text rows are old-format and must be rejected.

## Not done
The 192 old rows are not rewritten; they stay on the draft path. Callers that file a non-spec (office-watchdog alarms, fix-cap takeover jobs) must pass --draft.
