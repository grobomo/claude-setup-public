# Lesson: a `claude -p` started from a worker run has no login, so test it against a local mock API (#1746)
Topics: workers testing

A child `claude -p` inside a worker run answers "Not logged in" with zero tokens and exit 0 (the error is in the JSON `result`, `is_error` true). Everything about the client (RAM, hooks, permission modes, `--max-turns`, `--max-budget-usd`, `--json-schema`) can still be measured by pointing `ANTHROPIC_BASE_URL` at a throwaway local mock that streams a fixed reply, with a dummy `ANTHROPIC_API_KEY`. Two traps: `--no-session-persistence` leaves a hook no transcript to read, and `pkill -f` with a pattern that also matches your own command line kills your own shell.

Check: see wiki/reports/rebuild-spike-1728.md, "Method".
