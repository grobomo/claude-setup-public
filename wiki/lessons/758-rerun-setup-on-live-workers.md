# Lesson: a new setup step must reach live workers (#758)

**Lesson:** a step added to `tools/setup-worker-account` only reaches workers set up after it. Workers that already exist stay stale until setup runs on them again.

- Seen 2026-12-16: claude5 (remote) was set up before #713 added board.env. `tools/read-card` got 404, so the worker worked from its brief and missed card updates.
- Fix: re-run setup (it can safely run twice). Remote: `RUN="tools/login-remote-worker --run HOST USER" SKIP_RULES=1 tools/setup-worker-account USER`.
- Check: the same command with `--check` prints no FAIL lines. #758 makes this a daily health check.
