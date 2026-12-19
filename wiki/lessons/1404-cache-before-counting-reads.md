# Lesson: count "twice in a row" per fresh read, not per call (#1404)
Topics: workers

A watcher that is polled often (show runs from the watchdog and the app) must cache the slow measure and count consecutive failures only when a fresh read happens, or two quick calls look like two failures. Also: a test that deletes the cache to "reset" can wipe the very state under test (the queued-since stamp), so the check passes for the wrong reason; prove it with a mutation at the boundary (50% exactly).
