# Lesson: every `claude -p` helper run fires the user's SessionStart hooks, so a hook that consumes a file must check for -p first (#1833)
Topics: workers

A SessionStart hook in `~/.claude/settings.json` runs in every Claude of that user, headless helpers included. `show-session-facts.sh` moves `handoff.md` and `session-state.md` out of the way after showing them, so a claim-judge run archived the handoff the manager had written for a planned restart. The same hook also put about 15k tokens of facts into each one-claim judge run.

Rule: a hook with a side effect (move, delete, mark shown) or a big output checks first whether its first claude ancestor was started with -p/--print (as `headless()` in keep-working-on-stop.py does, #84). A -p run that is real work (route-start workers) sets `CLAUDE_WORK_SESSION=1` to opt back in. Tests that run such a hook must pin `SESSION_HEADLESS=0`, because workers run the tests under a -p ancestor.
