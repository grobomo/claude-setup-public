# Lesson: on a loaded server, wait longer before calling a UI check failed (#951)

- A 30 s Playwright timeout that fails on a busy box (load > CPUs, low free RAM) is a slow server, not a bug. The check now sets `SHOT_TIMEOUT_MS=90000` and says so in one log line.
- On a timeout the check prints loadavg and MemAvailable, so the next reader can tell slow from broken.
- An empty log with rc 255 is now explained (podman failure, OOM kill, or --timeout) instead of silent. Cause of the original run 2 is unproven: it could not be reproduced here.
- **Lesson:** test thresholds with fake /proc files (hooks LOADAVG, NPROC, MEMINFO) and pin them for the whole test file: the real server was busy and made an old test fail.
