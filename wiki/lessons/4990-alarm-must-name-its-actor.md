# Lesson: an alarm must name the job that should have fixed the fault (#4990)
Topics: workers testing

A watchdog that only says "stuck" reaches a human after a fixed wait. Make it name the automatic job it expects (here the router rebase run) and check for that job's start row: no start -> alarm early; started -> wait longer. Also pin the happy path with a fixture test before blaming the router: the plain approved + conflict case already worked.
Check: tests/test_worker_alarm_stuck_approved.sh C7, C8.
