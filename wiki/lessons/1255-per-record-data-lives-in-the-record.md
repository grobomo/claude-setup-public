# Lesson: do not make a shared file the place every new record must edit (#1255)

A first design had a map file plus committed generated pages, so every lesson PR had to edit the map and rebuild pages. Parallel PRs then conflicted or went stale. Now a record carries its own `Topics: a b` line, the map only back-fills old records, and pages are built on demand, not committed. `--check` fails only for a record with no topic.

Rule: put per-record data in the record, and generate aggregates at build time.

Check: a lesson with `Topics:` and no map line passes (test in tests/test_build_wiki_topics.sh).

Topics: wiki-and-docs workers
