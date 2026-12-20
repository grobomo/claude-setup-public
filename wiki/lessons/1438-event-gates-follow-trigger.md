# Lesson: when a workflow moves from push to pull_request, check every step that tests the event name (#1438)
Topics: testing board-and-github

test-modules picked its jobs with `[ "$GITHUB_EVENT_NAME" = push ] || all`: anything not a push ran every job. Adding a `pull_request` trigger alone would have made each PR run all ~25 jobs instead of the few its files need, so the change looked right but cost more CI time.

Rule: before changing a workflow's triggers, `grep -n EVENT_NAME` (and `github.event_name`) in it, and gate the "run everything" case on the events that really need it (main pushes, `workflow_dispatch`). The new `tools/check-workflow-push-triggers` refuses the other half of the mistake: an unrestricted `push` next to `pull_request`, which starts two runs per PR push (#1329).
