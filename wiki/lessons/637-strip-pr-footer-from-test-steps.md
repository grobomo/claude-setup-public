# Lesson: text cut from a PR body carries the PR footer; strip it before reposting (#637)

`board verify --test FILE` posted the file as-is plus its own "Tap ok" line. When the file was the last section of a worker PR body, the user also saw the attribution footer ("Generated with Claude Code", Co-Authored-By) and the worker's own "Tap ok" line, twice asking the same thing. Fix: post_test_steps drops those lines, then appends the single ask.

Check: any tool that reposts PR-body text to a user should filter the boilerplate the PR template adds; test with a fixture that has the footer (V7 in tests/test_board.sh).
