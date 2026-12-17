# Lesson: a test of a tool must fake every outside read, not just the ones you know (#1149)

The comms test ran the real `tools/worker-alarm show` with only its env file faked. The tool also ran `gh pr list` for its OLD PR alarm and read state under XDG_STATE_HOME, so the test passed in CI and failed on a host with a live gh login.

- Set every path and command the tool reads (ALARM_PRS_CMD, ROUTE_DB, XDG_STATE_HOME, WORKER_STATUS_DIR) to the test dir.
- Add a guard that plants live-looking data (a fake gh on PATH) and proves it is ignored.
- The tool's STATE ignores STATE_DIR; read the tool, do not assume.
