# Lesson: a hook-blocked Bash call ran nothing, not even its allowed parts (#1728)
Topics: shell-and-scripts general
<!-- Index: Lesson: a hook-blocked Bash call ran nothing, not even its allowed parts (#1728) -->

While #1728 sat in Waiting on user, the task-line hook (`modules/claude/continuous-work/require-task-line.py`) allowed only a short list of commands (see [[1728-fix-the-task-line-not-the-command]]). To save calls I joined steps in one Bash call: an allowed `tools/doing "..."` followed by a refused file write. The hook said no, and I read the reply as "the second part failed". Wrong: nothing ran. The task line had not changed either, so the next calls were refused for the same reason.

Why, from the code: `allowed_command` splits the command on `&&`, `||`, `;`, `|` and newlines (`SEGMENT`, line 57) and returns True only when `all(...)` segments match the allowlist (lines 136-146). One bad segment makes `main` exit 2 (line 174). Exit 2 from a PreToolUse hook denies the whole tool call, so the shell never starts. There is no "partly ran" state.

So after a hook refusal, assume no side effect happened: nothing was written, posted or switched. Re-run the allowed part alone, and check its effect (for example `tools/doing` then read the task line) before the next step.

Check: a Bash call came back "refused by hook"? Treat every segment as not run, and re-run the one you need on its own.
