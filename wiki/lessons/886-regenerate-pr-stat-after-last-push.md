# Lesson: regenerate the PR body facts after the last push (#886)

PR bodies drift from their diffs because they are written before the last fix push. Later commits add files and test checks, but the body keeps the old stat line and the old "N passed" (#642: "19 passed", 21 checks; #640: wrong line counts). Each drift costs a review round.

Rule: after the last push, regenerate the stat with `git diff --stat main...HEAD`, paste it, and rerun the tests for the count. `tools/grade-worker-pr` now checks both: `stat` (every PR file is in the body's stat) and `counts` (a "passed N" claim is not below the test file's added `check` calls).

Check: `tools/grade-worker-pr N` shows `stat ok, counts ok`.
