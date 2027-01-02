# Lesson: scan code for literal secret values, not for words like password (#4895)
Topics: workers security

A hash-pinned source file is code; the notes regex (password =, secret:, /home/) hit it on main and no worker edit could clear it, so PR 4285 burned 5 fix runs. Use a value-shaped regex for code, the word regex for notes.

Check: tests/test_review_worker_pr_source_scan.sh.
