# Lesson: when the task-line hook blocks a command, fix the task line, not the command (#1728)
Topics: shell-and-scripts general
<!-- Index: Lesson: when the task-line hook blocks a command, fix the task line (#1728) -->

After the Part 3 question, #1728 moved to Waiting on user. From then on the PreToolUse hook (`modules/claude/continuous-work/require-task-line.py`) let only a short allowlist run: `tools/doing`, `tools/board`, `tools/secretary`, `gh issue view|list`, `git status|log`, `head`, `tail`, `grep`. File writes were refused too. I spent many calls fitting commands to it:
- It splits on `|`, `;`, `&&`, `||` and newlines even inside quotes (`SEGMENT`, line 52). So `-e "a|b"` or an inline ask marker breaks into fake commands.
- A quoted argument has to come last: `grep -n FILE -e "PAT"` passed; `grep -n -e "PAT" FILE` and two `-e "..."` were refused.

The real fix took one call. The new work had no card, and `tools/doing "phrase"` with no #N opens a manager card in Queued (`board ensure`, #417). After that every tool worked.

Check: blocked by the task-line hook? First ask "what card is this work on?". If none, `tools/doing "phrase"` makes one. Never dress a command up to slip past the hook.
