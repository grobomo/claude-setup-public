# Lesson: a lint that only checks a command's shape misses a command that is safe but wrong, so run the read-only ones on the PR tree (#3122)
Topics: testing

- Wrong: --lint in tools/run-live-checks only ran allowed(), so a grep line for a key the file did not have (PR 2747) failed only after deploy.
- Rule: when a check is read-only and its input is in the checkout (grep, test on a tracked file), run it in CI too; skip, with a SKIP line, what only exists after deploy, and never run network or code lines.
- Gotcha: a test fake must be named uniquely ($T/fakebin was already a file) and needs a positive control, or "fake was not called" passes vacuously.
