# Lesson: when two tools copy the same container flags, a fix to one is not a fix; pin them together with a test (#906)

#864 fixed tools/check-comms-app-browser: the browser image's USER `browser` (uid 1000) beats `--userns=keep-id`, so the container could not write the caller's 0700 output dir and needed `--user UID:GID`. tools/snap-live-app builds the same podman command (it was written from the first one) and did not get the fix, so it failed on the server with the same `PermissionError: [Errno 13] Permission denied: '/out/snap-....png'`.

Fix: the same `--user` flag, plus a test (T6m in modules/comms-app/tests/test_snap_live_app.py) that takes the `--user`, `--userns`, `--cap-*` and `--security-opt` flags from both tools and fails when the two sets differ. A shared helper would have been the cleaner root fix, but one tool is bash and one is Python, so it would mean a new file both call; a 10-line test pins the same thing.

Gotcha found by the mutation check: the first version of the test matched `--user` inside `--user-data-dir` (a Chromium flag in the in-image script) and still passed with `--user` removed. Match whole tokens only.

Proof without the full browser (worker accounts cannot run Playwright in the image, lesson 694): run `python3 -c 'open("/out/x","w")'` in the image with the old flags and with `--user`. Old: Errno 13; new: the file is written.

Check: `python3 -I modules/comms-app/tests/test_snap_live_app.py` prints `ok   T6l` and `ok   T6m`.
