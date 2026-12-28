# Lesson: a pain producer must skip a no-verdict row, and name the count the dispatcher uses (c-938)
Topics: pain workers testing
<!-- Index: Lesson c-938: a no-verdict row is not zero; name startable of queued || pain -->

What happened: pain case c-938 (idle_with_work, 32 idle stretches over 20 min in 11.5 h) said "idle with 85 startable" while the router said 0 could start: the P0 rules (#1728) and a pin held all 85. The producer copied queued_ok, the count before the start rules, so the case read as a dispatch fault when it was a supply one. Also 172 of 442 router ticks in the window lost the router lock ("lock-held"): those rows carry queued_ok 0, and when one was the newest tick the producer said 0 work and the sensor went silent.

Rule:
- A row that says "no verdict" (lock-held, error, timeout) must be skipped, not read as 0. Zero is a real answer and silences an alarm. Mirror the rule other readers already use (lock_held() in tools/worker-alarm).
- Pass on both counts: what is queued and what the dispatcher lets start now (#3509). The trigger can use one, but the evidence must name both, so the reader can tell dispatch (startable > 0) from supply (startable 0, queued > 0).
- Keep the trigger when you fix the evidence of the only live raiser (decision 0244): idle beside held work is still the pain.

Check: tests/test_pain_producers_default_sources.sh (c-938 tick fixture: P0 rows plus a newer lock-held tick) and tests/pain/test_sensor_idle_with_work.py; a mutant that reads queued_ok or keeps lock-held rows fails them.
