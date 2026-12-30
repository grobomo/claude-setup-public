# Lesson: a new kind of run that opens PRs needs a fix path for those PRs, or they pile up red (#4209)
Topics: workers

Pin-step runs (#3580) opened PRs but kept their state in their own table, and the fix flow only walks routes rows, so their red PRs never got a fix run (RCA 0072). When adding a producer of PRs, ask "which loop sees its PR go red?" and test it with a fixture red PR. Fix first, new work second: a worker with an own red PR gets the fix run before any new step.
