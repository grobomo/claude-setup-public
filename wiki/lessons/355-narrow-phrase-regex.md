# Lesson: a phrase filter must name the exact phrases, not a prefix (#355)

The stop hook's CLAIM regex had `while (you|...)`. It was meant to catch "while you wait/sleep" (a false claim that work goes on), but it also matched "decide while you are away", which blocked a valid WAITING stop three times. Match the full phrase (`while you (wait|sleep)`) and add a test for both a phrase that must hit and one that must not.

Also: the hook skips itself when it runs under `claude -p` (headless), so its tests fail in a worker session for no real reason. Run them detached (`setsid -f bash -c "..."`) so the hook's parent chain has no claude.

Check: `bash modules/claude/continuous-work/tests/test_work_hooks.sh` shows `passed N, failed 0` when run detached.
