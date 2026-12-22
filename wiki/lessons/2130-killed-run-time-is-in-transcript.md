# Lesson: a killed worker run prints nothing, but its own transcript pairs every tool call with its result time, so the lost hour can be measured (#2130)
Topics: workers
A `claude -p` killed at the time limit leaves 0 bytes of output. The worker account's `~/.claude/projects/*/*.jsonl` has a timestamp on each tool_use and tool_result; the gap is the wait. In #2130 nearly all lost time was waiting: polling a background push and loops of `git ls-remote`, not thinking.
