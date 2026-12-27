# Lesson: test "at most once" by file content, not file count (#3601)
Topics: testing

A rewrite of the same file name keeps the file count at 1, so a count check missed the mutant. Add rows between the hits and assert the first file is unchanged.
