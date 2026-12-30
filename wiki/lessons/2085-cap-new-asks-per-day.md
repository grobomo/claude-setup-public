# Lesson: cap how many new questions reach the user per day, and queue the rest, never drop them (#2085)
Topics: workers board-and-github

A cap on OPEN asks (#1534) does not bound the daily flow. A day cap needs three things: an exempt list that always posts (approvals), a distinct exit code (4) so callers do not read "held" as a failure and retry, and a queue plus one digest so no question is lost. The exempt rule must be computed from the stored text, because the count is read back from the outbox.

Check: `bash tests/test_secretary_ask_day_cap.sh`; mutate `k < cap` or the exempt test and it fails.
