# Lesson: anything the manager must see goes in the first 1.5 KB of session facts, not at line 8 (#4988)
Topics: testing workers

The harness shows a 2 KB preview of SESSION FACTS (about 10 KB). The watch list sat at line 8 behind an uncapped open-ask line, so it was cut off and the manager never saw 63 failing notes. A test that only checks "the text is printed" passes. Assert the position and the byte count of what must be seen, and cap every free-text line above it. A note that checks itself on a timer needs no one to remember it.

Check: tests/test_watch_list_unseen.sh.
