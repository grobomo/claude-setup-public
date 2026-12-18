# Lesson: put the browser behind a small driver interface so the safety rules test without a browser (#1205)

The runner's locks (target, URL, deny list, stop, time box, masked audit log) are plain logic. With a 5-method Driver, they run against a stdlib fake console, no Playwright or provider needed, and a real driver is a later swap.

Check: `bash tests/test_console_runner.sh`; mutate the deny check or the masking and a test fails.
