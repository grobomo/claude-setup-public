# Lesson: a user-level hook also fires for every `claude -p` run of that Linux user, so a hook that changes shared state must check whose session it is (#1744)
Topics: workers testing

A UserPromptSubmit hook in ~/.claude/settings.json runs for the interactive manager AND for every headless `claude -p` (claim checks, judges, agents). mark-board-working.sh removed the manager's idle flag on each of them (1376 runs in 8 h on 2026-12-20), so the wake path exited silently.

- Fix pattern: the writer stores its `session_id` next to the state (claude-idle.sid); the clearer acts only when its stdin `session_id` matches (source: https://code.claude.com/docs/en/hooks, common input fields).
- The hooks docs name no field for "headless"; the /proc parent walk for `-p`/`--print` (#84) is the detector.
- Gotcha: the tests themselves run inside a worker's `claude -p`, so a headless check in the code under test sees the test as headless. Pin it in the test with an env override (MARK_HEADLESS=0).
