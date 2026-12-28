# Lesson: a new last line in a hash-chained log breaks every reader that checks the last line (#3654)
Topics: testing security

Card #3654 made the survey log end in `session closed` instead of `survey done`. `survey_summary.py` and `run_change.py` both refused a log whose last line was not `survey done`, so the change test failed at once (found by running the neighbouring console tests, not only the new one).

Rule: before adding a line at the end of an audit log, grep for the old last-line text (`grep -rn "survey done"`) and update each reader and its test. Accept the new tail explicitly (`survey done` then `session closed`) and keep refusing the bad one (`session still open`). A reader test that cuts "the last line" must cut as many lines as the new tail has.
