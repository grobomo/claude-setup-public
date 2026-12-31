# Lesson: a runbook names who runs each step, and only the person with the right gets it (#4315)
Topics: workers security

The VPS B run said "Needs the user and manager" on 14 steps. The manager has no root and no credential, so the step could only wait. A step that needs root is a gsu steps file the user runs; the worker plans and reads the pass/fail lines; the manager reviews PRs. A steps file takes plain words only, so values that must not sit in the repo (target address, customer lines) are typed at the root terminal and checked by a small wrapper.
Check: `bash tests/test_assisted_console_run_roles.sh` (put "Needs the user and manager" back in the how-to and it fails).
