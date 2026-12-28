# Lesson: check that a limit line exists above the step, not only its size (#3849)
Topics: gsu

A size check passes when the `# limit` line sits below the step (the plan would then apply it to the wrong step). Test position and value separately, and let the test take file arguments so a temp copy proves the failure case.
