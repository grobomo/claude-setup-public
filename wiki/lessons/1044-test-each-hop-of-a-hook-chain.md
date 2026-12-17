# Lesson: a hook passed through several scripts needs a test at every hop, not only at the first (#1044)

The UX walker's `--run SCRIPT` travels three scripts: `tools/check-comms-app-browser` sets `SHOTS_PY` on the container, `take-screenshots.sh` starts the sample-data app and calls `SHOTS_CMD`, and `run-in-browser-image.sh` finally runs `SHOTS_PY`. The first tests used a fake podman, so they proved only the first hop: the env var was set. A mutation that made the last script ignore `SHOTS_PY` passed every test. Running that script for real with a fake Chrome and a fake curl on PATH (2 lines each) closed the gap in under a second.

Also: in this account the browser image cannot run its own node (#694), so the browser part of the new test could not run here at all. It runs in the CI job that already has Chrome (take-screenshots.sh calls it), and the PR touches `modules/comms-app/`, so that job runs on it.

Check: for each env hook, run `tools/run-mutation` on the line that READS it (not the one that sets it); the test suite must fail.
