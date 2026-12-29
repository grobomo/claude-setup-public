# Lesson: a post-once dedup file must be seeded, not trusted empty, when it is missing or unreadable (#3824)
Topics: workers

A "post each event once" memory file that starts empty treats every old event as new: with 1,487 closed p0-of cards the first tick (or a corrupt file) would post 1,487 notes. On a missing or unreadable file, write all current keys and post nothing; also cap posts per tick so a burst of real events cannot flood a card.

Test: tests/test_split_event_notes.sh S1, S2, M1, M2.
