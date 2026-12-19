# Lesson: check that the code a card builds on is merged before you plan on it (#1446)
Topics: wiki-and-docs workers

The card assumed `is_open()` and "draft" handling from #1443, but that PR was still open and main had neither. Check `git grep` on origin/main and the PR state first, then split: do the part that stands alone, and name the rest as waiting on the open PR.
