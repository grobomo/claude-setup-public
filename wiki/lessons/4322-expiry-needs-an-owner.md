# Lesson: a time limit on a state file needs someone who deletes it (#4322)
Topics: workers testing

The plan said "a duration ends the assignment", but ASSIGN-UNTIL was only read for display (the chip); nothing deleted the assignment when the time passed. Before adding a time field, grep who reads it for decisions. Here the one writer (tools/assign-worker, decision 0124) got `--expire`, and the app calls it on every GET api/assign.

Gotcha: `assign-worker --clear` restores the card the worker had before (RCA 0057), so an expired assignment can bring back an older one, without its old end time. A test that reassigns the same worker twice hits this; use a fresh worker per case.

Check: `python3 -I tests/test_comms_app_assign.py`; mutate the expire test in tools/assign-worker and the test must fail.
