# Lesson: when a counted tool calls another counted tool, mark the child call or one action is counted twice (#1134)

The manager duty ledger counts calls of approve-pr, secretary say, board move and others. approve-pr itself runs `secretary say` for its trail comment, so one approval would have been two rows (duty 1 and duty 3). Fix: each tool exports `MANAGER_DUTY_NESTED=1` after recording, and the ledger skips nested calls. Second trap: "run by the manager" is not "run as the manager's login", because the router timer runs as the same login. A Claude session (env `CLAUDECODE`) marks a hand call. A mutation that removed the nested export in route-act was first NOT caught: the test stub never called a counted child. Make the stub a counted tool, then the mutant dies.

Check: a test that runs the parent with a counted child and expects exactly one row.
