# Lesson: a check that prints "skip" is not a pass, so record it as skip in a plan status (#1713)
Topics: workers wiki-and-docs

When updating the #1420 plan status, tools/check-manager-repo-project (#1711) exited 0 but printed "skip": a worker token cannot read the manager repo. Exit 0 alone would have let the status say "verified". Read the output, not the exit code, and keep it with tools/keep-output so the claim cites a file. Note who must run the check to get a real pass (here the manager).
