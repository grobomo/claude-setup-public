# Lesson: a fix path keyed on route rows misses PRs with no row (#1542)
Topics: workers testing

The #1524 standby send-back only saw routed rows, so an orphan PR (no route row) sat unfixed while workers idled. When you add a rule for "routed" things, ask which things exist without a row, and test that case too.

Gotcha: in a P0 test the P0 card must be Now (active); a blocked Queued P0 card makes P0 "pending" and the path never runs. Negative checks: match "--fix", since the split run also logs "start".
