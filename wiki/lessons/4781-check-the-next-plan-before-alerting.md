# Lesson: before alerting a human, check whether automation already handled it (#4781)
Topics: security

A watcher that always raises an item duplicates work once another system (the approval queue) fixes the same thing. Compare the alert's subject with the other system's output first. Gotcha: test runs are only read from the last 3 run dirs, so new fixture runs need names that sort last and are unique.
