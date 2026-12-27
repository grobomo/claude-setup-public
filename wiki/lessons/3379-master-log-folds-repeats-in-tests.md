# Lesson: tests that call tools/master-log twice with the same kind and subject need a fresh MASTER_LOG_DIR per case, because master-log folds repeats via master.state (#3379)
Topics: testing shell-and-scripts

Deleting master.jsonl between cases is not enough: master.state still remembers the fingerprint, so the second line is folded and the file never comes back. Make a new directory per case (a small `newj` function), and set MASTER_LOG_JOURNAL=0 so a test does not write to the real journal.
