# Lesson: when a tool starts calling a new helper, its old tests must point the helper's state at a temp dir, or they read the live server state (#1247)
Topics: testing workers

- What happened: `tools/review-worker-pr` now runs `tools/check-process-evidence`, which reads the router's route state (`ROUTE_OUT`, default under `~/.local/state`). The existing review tests still passed, but they were reading the real route files of whatever card number the fixture used.
- Why it matters: such a test passes or fails depending on what the live router did that day, and a test on a worker host can read state it should not.
- Rule: when you add a call to a helper, grep the helper for every env var with a live default and set each one to `$T/...` in the caller's test file (here `ROUTE_OUT=$T/routes` in `tests/test_review_worker_pr.sh`). An `*_CMD` override (`EVIDENCE_CMD`) lets one test break the helper on purpose.
