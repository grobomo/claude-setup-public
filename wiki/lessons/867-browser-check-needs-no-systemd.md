# Lesson: a test harness must set every env var that picks a wrapper command, or the image's missing tool fails the test (#867)

The comms-app browser check failed "light" and "dark" with a 10 s `wait_for_selector` timeout on the link summary. The app runs the summarizer under `SCOPE_CMD`, default `systemd-run --user --scope`. The browser image has no `systemd-run`, so the app answered 502 and the text "line one" never appeared. CI passes because its runner has systemd. The failure looked like load (a timeout) but it is deterministic: a bigger timeout would never help. Other tests already set `SCOPE_CMD=''` (test_serve_comms_app.sh) and lesson 726 had to set `SCOPE_CMD=env` by hand; the harness itself never did.

Fix: `take-screenshots.sh` exports `SCOPE_CMD=` (empty). No-browser test: test_screenshots_no_systemd.py (harness value gives 200; the default without systemd-run gives 502). Mutation: renaming the export is caught.

Also: the #281 matrix used bare `page.click`, which retries 30 s on a covered button and then reports one unreadable timeout. It now taps through `lib/tap_explain.py` with the full default wait (a short one adds false FAILs under load) and, only after a real failure, names the case and the element on top. Stub-page test: test_tap_explain.py. The real cause of the #281 failure is NOT proven: this account cannot exec the image (#694), so no browser run was possible here.

**Lesson:** a timeout on "wait for text" can be a hidden error reply, not slowness. Before raising a timeout, look at what the server answered (log, status). A harness should set every env var that selects an external wrapper.

Check: `python3 -I modules/comms-app/tests/test_screenshots_no_systemd.py` prints "failed 0".
