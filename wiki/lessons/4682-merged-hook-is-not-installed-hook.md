# Lesson: a merged hook is not a running hook; check the live settings file (#4682)
Topics: workers testing

The #4380 guard was merged on 2026-12-30 but never put in the manager's settings.json, and the manager then did the hand work it should refuse. Root cause: install needed a person, and the only test was a question to the user.

Pattern: every hook gets (1) an installer that deploy runs, (2) a drift check that re-adds it, (3) a test that runs the installed command, not just the script.

Check: `grep -c deny-manager-hand-work ~/.claude/settings.json` is 1 or more.
