# Lesson: when no browser is installed, test a driver's guards against a stand-in and print SKIP for the real run (#1295)
Topics: testing security

The console runner driver had to be tested where Playwright and chromium are not installed. A small stand-in for the Playwright objects (context, route, page, locator) runs the same checks: network lock, popup refused, one-match click, fresh profile arguments. The real-browser half of the same suite runs only if a browser launches and otherwise prints SKIP, so the gap is visible in the output and the README, not hidden.

Check: `bash tests/test_console_runner_driver.sh` prints "SKIP part B" on a server without a browser; say that in the PR.
