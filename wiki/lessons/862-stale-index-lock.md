# Lesson: a killed git command leaves index.lock

- A killed `git status` (low memory, full swap) leaves a 0-byte `.git/index.lock`. Nothing removes it, so every timer run fails with "index.lock exists" until someone deletes it (2026-12-16: deploy-main down 14 min).
- **Lesson:** any repo that timers touch needs a stale-lock rule: remove the lock only if it is old AND no process holds it open (scan `/proc/*/fd`; `fuser` may be missing). Young or held: skip quietly, alarm after a few skips.
- **Lesson:** test "held" with `sleep 30 8<lockfile &`: an old file alone must not be enough to delete it.
