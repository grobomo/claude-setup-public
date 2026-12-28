# Lesson: a test file main adds is a shared file when it tests your files, even if you never touched it (#3800)
Topics: board-and-github testing

A path-intersection check ("does main touch a file the PR touches?") misses the case where main adds or changes a test that runs for the PR's files: the PR's green CI never ran that test against the PR. Ask the test map (`run-local-tests --list PR_FILES`) and count those tests as overlap; if the map cannot be read, treat it as overlap (refresh, not merge).
