# Lesson: a send-back is answered only by a push from a run that started after it (#3040)
Topics: board-and-github testing
<!-- Index: Lesson 3040: send-back needs a run that saw it || route-prs compares with the fix run start -->

On PR 2681 a fix run for red CI was already running when the manager sent the PR back (run 15:20, send-back 15:29:12, commit 15:29:32). A commit-date rule counted the send-back as answered, though the worker never read it (decision 0069).

**Lesson:** "newer commit" is not "answered". Compare with when the pushing run started: tools/route-prs reads fixes.last from routes.db (read-only). Run started before the send-back -> still changes. No fixes row -> the old commit-date rule.

**Lesson:** the router fix path already starts a run for "changes" without a "fix" (route-cards-to-workers, fix()), so keeping changes true is enough to start one run with the ask.

**Lesson:** tools/route-prs is a bash heredoc: an apostrophe in a Python docstring breaks the shell quoting. Avoid it.
