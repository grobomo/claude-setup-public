# Lesson: a tool name in a comment can be invented, so test it (#668)

A queue step comment said "reboot after (claude-reboot)". No such tool exists; reboots go through a gsu plan ending in `gsu-run shutdown -r +1`. Nothing checked comments, so the made-up name sat in a file a human follows. `tests/test_steps_tool_names.sh` now checks every `claude-*` word and `tools/*` path in `wiki/queue/*.steps` comments against the repo.

Check: put a fake name in a step comment and run the test; it must FAIL.
