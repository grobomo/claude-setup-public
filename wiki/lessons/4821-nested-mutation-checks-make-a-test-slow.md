# Lesson: a test that runs run-mutation on itself costs a full baseline plus a mutant run per mutant (#4821)
Topics: testing workers

Two planner tests looked broken ("time out, leave to CI") after #4280. They were not: both pass, and on the commit before the lane change they were just as slow. Each ends with 4-5 `tools/run-mutation` runs of the test file itself, and each of those copies the tree, runs a baseline, then the mutant. In a clone with many untracked `.wt-*` dirs the copy alone is slow. Fix: start the mutants at once and wait, and prove the result in a clean checkout.
Check: time the test with the mutation tail off (PRB_MUT=1) before blaming the last change; run it in `git worktree add` of HEAD to leave out untracked dirs.
