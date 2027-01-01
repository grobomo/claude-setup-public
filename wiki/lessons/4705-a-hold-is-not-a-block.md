# Lesson: a wait whose release is the blocked thing itself is a deadlock; refuse it where it is written (#4705)
Topics: board-and-github workers

Check who a blocker belongs to, not only that it exists. Refuse at write time, and lift at read time what already got through. Gotcha: a test script with no final exit status makes run-mutation say NOT CAUGHT for every mutant; end with `[ "$fail" = 0 ]`.
