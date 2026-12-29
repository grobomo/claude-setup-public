# Lesson: a unit written by an installer heredoc is not refreshed by deploy; restore orphans from the installer (#4088)
Topics: deploy-and-services

- Gotcha: git has no copy of a heredoc-written unit, so a deploy that only refreshes installed units never brings a deleted one back.
- Pattern: render the installers into a temp dir and copy only the missing file; log one line.
- Gotcha: a retired unit stays "failed" until reset-failed runs, even after its files are gone.
