# Lesson: a per-agent counter must default to that agent's own data, not every agent on the host (#4684)
Topics: general

tools/count-hand-chores read all of ~/.claude/projects, so the manager's count also held the receptionist's and auditor's calls (7182 vs 6449). Claude Code names a project dir after the working directory with every non-alphanumeric char as '-', so the tool can find "its own" dir from the cwd.
Check: run it from a clone with a second project dir beside it; the TOTAL must not include the second dir (tests/test_count_hand_chores.sh).
