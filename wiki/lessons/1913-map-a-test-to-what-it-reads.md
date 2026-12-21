# Lesson: map a test to every path it reads, not only the code it tests (#1913)
Topics: testing

tests/phase5/test_replies_live.py reads modules/phase5/report-tasks.json and checks each named timer exists, but the local-tests map ran it only for modules/phase5/ and tests/phase5/. PR 1656 renamed a timer in modules/claude/continuous-work/, the test never ran, and main broke. When a test checks files outside its own module, map those dirs too, and add a test that derives the paths from the data and asks tools/run-local-tests (its commands()) whether they select the test; then a new target with no map line fails.
