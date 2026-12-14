# Lesson: a line offset drifts when the file is trimmed (#352)

**Lesson:** "show each new line once, by line offset" breaks on a file that keeps only its last N lines: at N lines, a new row pushes one out and the count never grows, so new rows are missed. worker-flags.jsonl keeps 200 rows. The hook stores the last shown row itself (and its time) and shows what follows it; if that row was trimmed away, it shows rows with a later time.

Also: flags were cut to 500 chars when saved, so the data was gone. Keep the whole (sanitized) text in the store, and cut only where it is shown.

Check: the test 21g in modules/claude/continuous-work/tests/test_work_hooks.sh keeps the file at 200 lines and still sees a new flag; the mutation "never save the mark" fails 21c, 21d, 21e, 21g.
