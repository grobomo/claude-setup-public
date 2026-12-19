# Lesson: a step timeout must fit the work, or the step does nothing forever (#1447)
Topics: workers deploy-and-services

The merge sweep hit its 300 s timeout (rc 124) three runs in a row. Each run restarted at the same PR, used the whole budget and merged nothing. #1430 gave the sweep its own budget, ordered OK PRs first and added a rotating cursor, so each run makes progress and stops itself before the outer cap.

Check: the "step sweep: Ns" lines in claude-work.log stay well under the 300 s cap.
