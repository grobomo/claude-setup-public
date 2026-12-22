# Lesson: a reader test that hand-writes its input file proves only the reader; feed it the real writer's output once (#1955)
Topics: testing

The `manual-session` scenario wrote its own mirror file with the key names the session brief reads, so it passed. The real clock code (`modules/clock/mirror.py`) writes `user_waiting` and `journal`, the brief reads `waiting_user` and `newest_journal`: with the real file, user items and the handoff silently vanish. Both sides had green tests.

How to apply: when two components share a file format, at least one test must pipe the producer's real output into the consumer. A fixture copied from the consumer's expectations hides any drift. Source: wiki/reports/rebuild-phase-4.md section 4b.
