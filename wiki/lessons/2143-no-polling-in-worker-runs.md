# Lesson: a worker run must never poll; end it and let the router handle the result (#2143)
Topics: workers

Polling a background push or another worker's branch burned 39 and 43 min of 60 (#2130). A push that is still running is reported as pending; a card that needs another worker's branch is blocked, so flag it.
