# Lesson: a test that stubs the whole command never runs the real arguments (#1658)
Topics: testing
<!-- Index: Stubbed command hides a missing -R (#1658) || test the real call with a fake gh on PATH -->

Tests set ROUTE_PR_FILES_CMD to a stub, so the real `gh pr list` (no -R, router cwd not a git repo) never ran and the P0 writer failed closed for hours. **Lesson:** stub the binary (fake gh on PATH that rejects a call without the flag), not the whole command, and lint for the bug class (tools/lint-gh-needs-repo).
