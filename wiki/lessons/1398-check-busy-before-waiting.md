# Lesson: in a status line, check "is the actor busy on it" before "is it waiting", or a busy worker reads as stuck (#1398)
Topics: comms-app

What happened: the comms app Now line said "claude4: PR 1066 waiting for the manager's OK" while claude4 was rebasing that PR. now_why() returned the review text before it looked at the worker's task line.

Rule: when several facts can explain a status row, test the live one (a worker's current task) first; stored state (a route row in review) is older. Word a waiting line about the thing that waits (the PR), and say what the worker is free to do.

Check: tests in modules/comms-app/tests/test_now_why.py ("#1398 busy on the card beats a review row").
