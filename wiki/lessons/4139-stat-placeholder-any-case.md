# Lesson: match a placeholder in any case, and check where it sits (#4139)
Topics: workers testing

A fixer that knew `STAT` but not `stat` left a second stat block, and the check never asked whether a code fence belonged in How to test. Compare placeholders with `.lower()`, and add a check for the place (a section), not only for the content. See wiki/rca/0059-stat-fence-in-how-to-test.md.
