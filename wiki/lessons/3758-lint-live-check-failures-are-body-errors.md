# Lesson: lint-live-check "flaky" failures were real bad Live check lines, so preflight now runs the same lint (#3758)
Topics: board-and-github testing
<!-- Index: Lesson: lint-live-check failures are body errors, lint them in preflight (#3758) -->

The CI health loop counted two lint-live-check failures as flaky. Both logs show the job did its work: a PR body had a Live check line with shell characters (a quoted grep), and one named a tool that is not an allowed check. The job is deterministic, so a fail means a bad body, not a flaky runner.

Rule: before calling a failing job flaky, read the failing step's own lines. When a CI job checks something a worker can check locally, run that check in `tools/grade-worker-pr --preflight` too. It now runs `tools/run-live-checks --lint` on the body and refuses with a `live:` line.
