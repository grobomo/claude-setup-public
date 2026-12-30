# Lesson: a bot PR's owner job must run as often as the merge gate checks it (#4329)
Topics: clock

A once-a-day job owned the PR, but hand-merge-pr checks it every few minutes, so it was refused 6 times. Also, "behind main" is not "conflicting": check mergeStateStatus BEHIND, not just mergeable. See RCA 0094.
