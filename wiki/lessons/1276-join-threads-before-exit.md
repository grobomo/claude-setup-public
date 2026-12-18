# Lesson: a test must let its background threads end before it exits (#1276)

test_flow_panel.py ended right after starting a background refresh. The refresh, a daemon thread, wrote "refresh failed" to stderr while Python was shutting down, and Python aborted ("could not acquire lock for <stderr> ... daemon threads", exit -6). On a quiet host the thread usually won the race; under the pre-push load it lost every time and blocked a worker's push. Rule: before a test exits, wait (bounded) for any thread it started, and check that it ended. To prove the race, print the busy flag at exit on the old code.

Topics: testing workers
