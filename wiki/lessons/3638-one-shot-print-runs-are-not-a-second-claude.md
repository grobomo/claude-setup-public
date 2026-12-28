# Lesson: a "claude -p" run is not a second Claude session (#3638)
Topics: workers shell-and-scripts

The another-Claude check in start-claude-work.sh matched every process named claude owned by the same user, so a one-shot `claude -p` / `--print` helper run blocked the manager start. Such a run ends by itself and holds no pane or memory-heavy session, so the check now skips processes whose argv has the whole word `-p` or `--print`.

Check: tests 14b (both flags start) and 14c (neither flag: still blocked) in modules/claude/continuous-work/tests/test_start_claude_work.sh.
