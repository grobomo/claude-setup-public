# Lesson: when a result channel is missing, read the log that already records it, bounded and anchored to the run's start (#2025)
Topics: workers testing

Local runs never went through `fetch_result`, so the router's note said "rc ?" even though tools/as-worker had written `route-N end rc=124` to its step log. Reading that log fixed it, with three guards: read only the tail (the log grows forever), match the whole line with a strict regex (anything else is ignored), and drop a line older than the run's start (else a previous run's rc is reported as this one's).

Check: tests/test_route_local_rc.py. Removing the start-time check makes "line before the start time ignored" fail.
