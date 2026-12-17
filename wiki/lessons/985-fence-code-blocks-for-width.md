# Lesson: use fenced code blocks, not indented ones, so the 38-column width check can see them (#985)

PR #743 added a 64-column command to modules/claude/role-agents/README.md as a 4-space indented code block. `tools/grade-worker-pr` checks width only inside ``` fences, so the PR graded green; only the later auto-review caught it (#985). The fix: a fenced block, split with a backslash so each line fits 38 columns.

Check: `awk '/^```/{f=!f;next} f&&length>38' FILE.md` prints nothing, and the file has no 4-space indented code blocks.
