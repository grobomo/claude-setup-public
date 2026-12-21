# Lesson: fold a timer into the runner with a thin wrapper that skips when not configured (#1870)
Topics: monitoring

A check script in checks/ needs exit 0 = ok. A job that alerts by itself (issue, ALERT file) needs a wrapper that turns "alert file exists" or "bad config" into exit 1, and skips (exit 0) on a host where it does not apply. Also: a new check file must be `git add`ed and executable before test 22 passes.
