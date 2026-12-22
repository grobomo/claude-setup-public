# Lesson: delete a file's readers together with it, and keep one reader per file (#2214)
Topics: testing queue

When a tool retires a file, every test and `local-tests.d` line that reads it must go in the same PR, or the retire PR fails CI (PR 1911). Make that cheap: allow exactly one test per steps file (`tests/test_queue_N_steps.sh`), enforce it with a lint, and let the retire tool remove that test and its map lines.
