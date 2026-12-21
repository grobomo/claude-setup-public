# Lesson: a table that must cover a folder needs a test that lists the folder (#1763)
Topics: testing board-and-github

The pain catalog must have a row for every wiki/rca page. A rule in a README rots; the test globs `wiki/rca/0*.md` and fails on a page with no row (and on a row for a page that does not exist). Pair it with a second table whose expected values are written out by hand (`rca-signals.json`), so editing only the catalog also turns a test red.

Also: checking the first guess against the source pages changed 2 of 22 rows (a restart does not fix a code bug), so write "does the fix address the cause" as a column, not an assumption.

Check: `python3 -I tests/pain/test_catalog.py`; rename a runbook or drop an rcas entry in a copy (tools/run-mutation) and it fails.
