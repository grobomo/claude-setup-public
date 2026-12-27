# Lesson: a supply alarm must count the cards a worker may start now, and treat a worker held on purpose as idle (#3509)
Topics: workers testing
<!-- Index: Lesson: a supply alarm counts what may start now (#3509) -->

What happened: during a P0 three workers sat idle for 40+ min (two in p0-standby, one pinned with no pin card) while the app showed "Alarm OK". LOW-SUPPLY compared queued_ok (79: every Queued card, all forbidden by the P0) with the free workers, and counted p0-standby as not free, so it never fired; and its line raised no pain, so no RCA item opened.

Rule:
- A "how much work is there" number must apply the same start rules the dispatcher applies (P0 only, pin only). The router now writes "startable" per tick row (startable_count in tools/route-cards-to-workers); the alarm uses it, else queued_ok for old rows.
- "Held on purpose" is not "busy". Keep it out of busy % (#555), but an alarm about idle supply must count it as idle (SUPPLY_FREE in tools/worker-alarm).
- An alarm that matters must also raise pain (pain() in tools/worker-alarm), or it is only a line nobody reads.

Check: tests/test_worker_alarm_p0_supply.sh (fixture of that P0 tick log) and tests/test_route_startable_count.py.
