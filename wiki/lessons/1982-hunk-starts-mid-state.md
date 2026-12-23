# Lesson: a diff hunk starts mid-file, so state like "inside a fence" must come from the file, not the hunk (#1982)
Topics: testing shell-and-scripts

A grader that toggles a flag on each fence line inside a hunk assumes the hunk starts outside any fence. When it starts inside one, the first closing fence flips the flag the wrong way and prose after it was width-checked as code (worker report on PR 1742, #1977).

Fix: read the new file (`git show HEAD:path`) and count fence lines before the hunk's `+start` line. Any per-line parser fed diff hunks has the same trap (lists, comments, heredocs).
