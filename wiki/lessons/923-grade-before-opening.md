# Lesson: run the grader before the PR exists, not after (#923)

Four worker PRs (#671, #677, #678, #679) failed the grade-worker-pr
lesson check. The rule lived only in the grader, and a worker met it
after the PR was open. Fix: `tools/grade-worker-pr --preflight BODYFILE`
grades the draft body against the branch diff and exits 1 when the
lesson or source check fails; the worker prompt (tools/route-start)
says to run it before `gh pr create`.

Check: when a machine rule keeps failing in review, ask where the
author could have run it first; put it there, not in a reminder.
