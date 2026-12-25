# Lesson: a mutation is only CAUGHT if the test ran; check the "Ran N tests" count (#3131)
Topics: testing

`tools/run-mutation ... -- python3 -I -m unittest tests.phase5.test_shadow_tick.CheckNotes` printed CAUGHT, but with "Ran 1 test": the module path did not import, so the error was the import, not the mutant. The same command from inside tests/phase5 (`python3 -m unittest test_shadow_tick.CheckNotes`) ran 3 tests and one failed on the mutant: a real catch.

How to apply: before trusting CAUGHT, run the same test command on the unmutated code and see it pass with the expected test count.
