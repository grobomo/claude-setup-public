# Lesson: a best-effort side copy (journal) must swallow every error and have a timeout, so the main write never fails (#2901)
Topics: shell-and-scripts testing
<!-- Index: Lesson: best-effort journal copy never fails the writer (#2901) -->

Hook the copy at the one place a line is appended (`_emit`), so spooled and repeat lines are covered too. Wrap it in try/except and give `logger` a timeout, because it runs under the log lock. Test with a stub `logger` first on PATH, a PATH without it, and one that exits 1.
