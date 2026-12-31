# Lesson: test a dotfile function by sourcing it with fake commands on PATH (#3333)
Topics: testing

Source the file in a test shell, put stub `tmux` and `tail` first on PATH that log their args, and assert on the log. Make the log dir an env override (TA_LOG_DIR) so the test needs no real home.
