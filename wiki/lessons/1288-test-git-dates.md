# Lesson: set GIT_COMMITTER_DATE on the commit, not on git add (#1288)

Topics: testing

`git log --since` reads the committer date. In a test repo, put `GIT_COMMITTER_DATE=...` in front of `git commit` (and `--date` for the author). Set on `git add` it does nothing. Also: `grep -c SECRET` counted the word in the printed checklist; anchor with `^SECRET`.
