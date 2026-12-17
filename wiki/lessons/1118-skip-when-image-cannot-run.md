# Lesson: a test of a real image must probe that the image runs, not only that it exists (#1118)

`podman image exists` was true here, yet Chromium in the image would not start on the host ("required file not found"). Run the real binary once (`--version`) before the test and skip with one line if it fails; otherwise the suite goes red for a host problem. Gotcha: a skipped live test proves nothing, so say in the PR that it was not run live.
