# Lesson: a new page that answers cards should call the existing reply route, not add one (#5117)
Topics: comms-app

The Open asks page answers through `api/reply`, the route every other answer button uses, so the comment, the duplicate guard, the audit line and `mark_answered` come for free and there is no new write scope. The list for the page comes from the same `open_asks` + `pending_ask` the red dot uses, so the two cannot disagree. Gotcha: a worker browser check on a busy host waits (loadavg above 2 CPUs) and can pass the 10 min call limit: start it detached with a log file and look at the log.
Check: `python3 -I modules/comms-app/tests/test_open_asks_route.py` prints "failed 0".
