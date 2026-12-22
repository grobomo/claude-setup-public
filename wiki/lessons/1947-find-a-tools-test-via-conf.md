# Lesson: to find a tool's test, grep tools/local-tests.d for the tool's path, not tests/ for its name (#1947)
Topics: testing

The card asked to add a test for `tools/phase5-measure` "if none" exists. `grep -r phase5-measure tests/` finds only a harness scenario, because the unit test is `tests/phase5/test_metrics.py`, named after the module it tests. The conf map `tools/local-tests.d/phase5-measure-1804.conf` names it on the line for `tools/phase5-measure`.

- Pattern: `grep -l 'tools/NAME' tools/local-tests.d/*.conf` lists the tests the pre-push hook runs for that file.
- Then run `tools/run-mutation` against the existing test before writing a new one: here a floor-for-ceil and a 20-to-3 sample-floor mutation were both caught, so no new test was needed.
- Gotcha: a duplicate test file would also be an orphan unless a conf line maps it.
