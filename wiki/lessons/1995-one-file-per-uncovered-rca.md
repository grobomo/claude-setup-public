# Lesson: a shared counter file conflicts in every parallel PR; use one file per item (#1995)
Topics: testing
A one-integer baseline was edited by every sensor PR, so each merge conflicted all the others. One empty file per uncovered RCA in tests/pain/uncovered.d means a PR only deletes its own file; git merges that cleanly. Same trick for any "ratchet" baseline.
