# Lesson: timeout -k exits 137, not 124, when it had to send KILL (#3246)
Topics: testing

A check that ignores TERM ends with rc 137; testing only 124 shows it as "exit 137". Test with a mock that traps TERM. Give a slow check its own budget instead of the shared one.
