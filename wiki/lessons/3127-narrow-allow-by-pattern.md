# Lesson: allow a file one kind of hit, not the whole file, so new forbidden names there still fail (#3127)
Topics: testing

A whole-file allowlist entry hides every future violation in that file. predict.py only needs to name `predict.` lines, so the separation test now scans it with the store-only pattern; `import rewards` there fails again. A test builds a temp copy with the bad line to prove it.
