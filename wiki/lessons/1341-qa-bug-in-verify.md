# Lesson: a card in Verify is fixed, so a finding tool must read the board column, not just the issue state (#1341)
Topics: board-and-github workers

Verify cards stay open until Done, so "open issue labelled bug" kept matching bugs whose fix had shipped, and 14 QA notes were held (#1341). Same rule as #915 (a blocker in Verify counts as done). Read the column from `board cards-json` (the shared copy, one call per run, only when a candidate exists) and fail closed: if the board is unreadable, every card stays a finding.
