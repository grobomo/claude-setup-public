# Lesson: side work that calls a slow service must not sit on the path that hands out work (#4488)
Topics: workers

A filer that ran inside `pick` made every split run wait for the board. Rule: return the result first, then start the side work as a detached child with its own non-blocking lock and a log file. Gotcha: a test that fakes the command with an env override never runs the default; test the default command too (here: gh with no -R read the cwd's repo).
