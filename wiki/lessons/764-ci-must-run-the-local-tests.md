# Lesson: a test that no CI job runs can rot unseen (#764)

Main was red locally after #529: `tests/test_approval_queue.sh` failed test 31 (a steps file called a path missing from the sudo allowlist). #529's CI was green because no workflow named that test. 44 of 83 `tests/test_*.sh` files were in no workflow, so they ran only on a worker's machine, when the worker remembered.

Fix (#764): one CI job runs `tools/run-local-tests` on the PR's changed files (`BASE=origin/<base branch>`). It reads the same `tools/local-tests.d` map workers use, so there is one source of truth and a new test needs no workflow edit.

Gotchas:
- `actions/checkout` needs `fetch-depth: 0`, or `origin/main...HEAD` has no merge base.
- Workers cannot push `.github/workflows/` files (no `workflow` scope): the YAML goes in the PR body for the manager.
- A map run is only as good as the map: `tests/test_no_orphan_tests.sh` (#762) keeps every test mapped.

Check: `for t in tests/test_*.sh; do tools/run-local-tests --list $t | grep -q . || echo $t; done` prints nothing.
