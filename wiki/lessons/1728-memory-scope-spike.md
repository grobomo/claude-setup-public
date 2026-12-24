# Lesson: a spike on a not-logged-in account proves nothing about model behaviour (#2736)
Topics: workers testing

Worker accounts have no login, so `claude -p` stops at "Not logged in" before any memory is read or written. The spike script then prints `unverified-not-logged-in`, and the howto must say "not proven" instead of repeating what the docs say.

- Test the script's logic with a stub claude that behaves like a logged-in one (shared dir: seen, own dir: not seen).
- Pin the howto's recorded lines in a test, so a flipped result fails.
- **Lesson:** a scope variable of ours (CLAUDE_ROLE, TASK_ID) is not a Claude setting. Only the documented key (autoMemoryDirectory) can limit memory, so test that one.
- Result once logged in (2026-12-24, 2.1.332, manager account, #2750): env-only sees=yes, settings-key sees=no, as the docs predicted. Worker accounts: still unproven.
