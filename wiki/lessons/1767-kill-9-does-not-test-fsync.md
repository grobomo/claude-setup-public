# Lesson: kill -9 of a process cannot catch synchronous=OFF (#1767)
Topics: testing

SIGKILL stops the process, but the OS still flushes data already handed to it, so a durability setting like `synchronous=OFF` only shows under power loss. The crash test therefore also asserts `PRAGMA synchronous` = FULL by name; that is what catches the mutation.

Check: `tools/run-mutation modules/hub/store.py synchronous=FULL synchronous=OFF -- bash tests/hub/test_crash_safety.sh` prints CAUGHT.
