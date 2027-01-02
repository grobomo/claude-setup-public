# Lesson: a gate that refuses hand work must check that the agent exists first (#5403)
Topics: workers testing

The chore gate (RCA 0174) reads the given secretary item and refuses the chore's own work only when `tools/chore-agent --list` names an agent for that kind. Refusing a kind with no agent would leave the manager with no path. The hook fails open (bad input, missing DB, failing list), so a broken gate never blocks the session.

Check: tests/test_deny_chore_hand_work.sh has a case "kind without agent: allowed"; mutating `chore in have` to `True` fails it.
