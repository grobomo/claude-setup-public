# Lesson: claude -p fires every hook event an interactive session does, so prove a hook question with one tiny sandboxed run (#2716)
Topics: shell-and-scripts testing
<!-- Index: Lesson: claude -p fires all hook events (#2716) -->

The spike (wiki/howto/claude-p-hooks-spike.md) showed SessionStart, UserPromptSubmit, PreToolUse, PostToolUse and Stop all fire under `claude -p` (2.1.332). Pattern: one call in an empty temp dir, `--setting-sources local` plus a temp `--settings` file, each hook appending its event name to a log. Your own hooks stay out, and the answer is a fact, not a guess. Gotcha: `--setting-sources` alone does not drop managed settings.
