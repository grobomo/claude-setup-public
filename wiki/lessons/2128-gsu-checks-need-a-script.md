# Lesson: a live check that needs root must be a pinned, allowlisted script, not loose commands in a steps file (#2128)
Topics: deploy-and-services testing

gsu runs only allowlisted paths, so C1-C3 (sudo, systemd-run --user, test -w, /proc) could not go into wiki/queue/2128.steps as they were written in the report. One root script (tests/live/check-worker-live.sh) holds them, is pinned by hash and named in allowlist.d. To test it without root, give it env hooks (SUDO, PROC, ...) that it refuses as root (#1737), and fake sudo as `env -i` so the env-strip check has something real to prove.
