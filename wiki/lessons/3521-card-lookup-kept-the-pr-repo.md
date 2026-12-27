# Lesson: a card lookup must use the board repo (REPO), not the PR repo (PUBLIC_REPO) (#3529)
Topics: workers testing

PIN-IDLE (#3521) looked cards up with `gh issue view N -R PUBLIC_REPO`, copied from the PR queries next to it. Cards live in the board repo, so every lookup asked the wrong repo and the alarm could never fire live. Its tests stubbed the lookup (ALARM_CARD_STATE_CMD), so they never saw the `-R`.

- Get the board repo from tools/board_repo.py (env REPO, else board.env), never from PUBLIC_REPO.
- When a test stubs a command, add one case that runs the real path with a logging stub on PATH and checks the arguments.
- Unknown repo: skip and say so once on stderr, never fall back to another repo.
