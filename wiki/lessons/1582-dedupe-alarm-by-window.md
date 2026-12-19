# Lesson: key a timer alarm on the thing's window, not on the tick (#1582)
Topics: deploy-and-services testing

A check on a 10 min timer prints the same WARN until the quota resets. Alarm on a key made from the reset time (plus date) and store it, or one outage sends six alarms. Record the key only after the send succeeded, so a failed send retries next tick.

Check: tests/test_alert_gh_limit.sh (3 ticks, one alarm; mutation of the dedupe test fails 4 checks).
