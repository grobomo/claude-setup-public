# Lesson: a producer default is only real if something records the data it reads (#3140)
Topics: pain

A producer with "no source" (#3112) needed a reader over existing records, not a new writer. Review files (REVIEW_DIR/pr-N-HEAD12.md) hold the verdict text; looked is derived from paths the text names, changed from the PR file list. **Lesson:** derive the missing fields from what exists, make the lookup injectable (FILES_CMD) so tests need no network.
