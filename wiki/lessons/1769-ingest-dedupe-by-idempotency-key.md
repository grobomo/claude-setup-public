# Lesson: dedupe a re-run ingest with the hub's Idempotency-Key, built from the source id and never from a clock value (#1769)
Topics: testing workers

The shadow ingest (modules/ingest) runs as repeated passes over a copy of the secretary queue. It keeps no "seen" file. Each hub write carries `Idempotency-Key: ingest:SOURCE:STEP` (SOURCE is the queue row's `gh_key`), so a second pass, or a pass after a crash between the message and the task, replays the first answer and adds nothing. A seen-file would be a second place that can disagree with the hub.

- A key must not hold anything that changes between passes: the deadline key uses a hash of the note and HH:MM, not the computed `due_at` (which moves with "now" when the time has passed).
- Test it through the real stub with objects counted on the hub, not by the script's own counters (a replayed write still counts as handled). Mutation: set the key to None on one write at a time; each must fail a test.
- A read-only open (`mode=ro`) of the queue copy needs its own test; nothing else fails when it is dropped, because the code never writes.

Check: `python3 -I tests/ingest/test_ingest.py`.
