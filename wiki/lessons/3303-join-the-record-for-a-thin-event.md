# Lesson: when an event holds only an id, join it with the current record list instead of widening the event (#3303)
Topics: general testing

The hub `case.opened` event carries only `case_id`, so the Phase 5 export could not say who owns a pain case, and the clean-day check skipped every case. Changing the hub event would touch the contract, both hubs and their tests. The export already talks to the hub, so it reads `GET /cases` once and maps id -> owner (the case's own owner, else the pain catalog's owner for its kind, the same rule as `modules/pain/storm.py`).

- Check first what the reader can already fetch; a join at read time is often one call.
- Reuse the owning module's fallback rule rather than inventing one, so both agree.
- Test the whole chain the "done when" names (export -> measure tool output), not only the mapping function.
