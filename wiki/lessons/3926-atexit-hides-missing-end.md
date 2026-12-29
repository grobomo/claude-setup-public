# Lesson: a test of an explicit cleanup call must disable the atexit fallback (#3926)
Topics: testing
<!-- Index: Lesson 3926: test explicit end() with atexit disabled || live_session -->

live_session.start() registers end() with atexit, so a mutation that drops
the explicit end() call still leaves meta.json ended once the process
exits, and the test stays green. The test runs the tool through a wrapper
that turns atexit.register into a no-op; then the mutation fails it.
