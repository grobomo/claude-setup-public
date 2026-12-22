# Lesson: test a reader with data the real writer made, not a hand-written dict (#2173)
Topics: ingest hub
<!-- Index: Lesson 2173: test a reader with data the real writer made -->

The builds tick, sync.py and shim.py all read payload["card"], while import_board.py writes "board_card"; each module's tests built the dict by hand with "card", so all passed and the shadow would have seen no task at all. A cross-module test that runs the real importer found a second mismatch at once: limiter.order died on the board's priority ("P1", null). **Lesson:** for every key a module reads from another module's output, add one test that produces the input with the real writer. Check: tests/phase5/test_builds_tick_import.py fails if a reader goes back to "card".
