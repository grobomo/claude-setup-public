# Lesson: when a folder layout changes, update the tools that check it (#339)

#318 moved new lessons to wiki/lessons/NNN-*.md, but tools/grade-worker-pr still only accepted wiki/lessons.md, so PRs 70 and 75 got "lesson FAIL" for a correct lesson. A rule that names paths is a copy of the layout: grep for the old path when you move things.

Check: `grep -rn 'lessons.md' tools/` after any layout change; tests/test_grade_worker_pr.sh covers the new folder, README alone, and code only.
