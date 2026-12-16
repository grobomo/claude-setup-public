# Lesson: code that sets a value another check enforces must use that check's rule (#763)

The secretary turned the first handed-over card into the manager's task line (#586). Two other parts judge that line: the require-task-line hook (the card must be in Now or Queued and not another agent's, #626) and the status-now health check (the line's card must be in Now). The hand-off picked a Pending approval card (#753) and a worker's card (#754), so the hook blocked every command and status-now failed. The fix (`not_mine` in tools/secretary) reads the same board snapshot the hook reads, plus the QA watch file for Verify, and falls back to the hand-off line, which the hook exempts and `done` clears.

The card first blamed `secretary say` as well; reading the code showed say never touches the task line or Now. The task line kept from the hand-off was the only path.

Check: when a writer feeds a gate, the test sets up a value the gate rejects and asserts the writer does not produce it (tests/test_secretary.sh 28i-28o).
