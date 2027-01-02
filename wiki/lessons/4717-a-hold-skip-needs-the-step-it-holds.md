# Lesson: a "the router holds it" alert skip must check that the waiting step is the held one (#4717)
Topics: workers testing

The OLD PR skip under P0 (#1838) assumed a PR without an OK waits for a fix run, which the P0 holds. A protected PR waits for the manager's OK, which the P0 does not hold, so it went silent for 12 h (PR 3980). When an alert is silenced for one reason, test the cases where the wait has another owner. Check: tests/test_worker_alarm_p0_manager_ok.sh.
