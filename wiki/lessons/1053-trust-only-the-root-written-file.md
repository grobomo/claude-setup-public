# Lesson: make the user-level checker trust one root-written file, and hash the bytes once (#1053)

- A guard that runs as the user it watches cannot protect its own anchor. Put the proof (a TOTP-approved anchor) in a root-owned file that only a root tool writes after the approval check; the guard only reads it and checks owner and mode.
- The root tool reads the user-writable baseline once (no symlink, size cap) and derives both the approval text and the anchor from those same bytes. Reading twice invites a swap between approval and write (TOCTOU).
- Test hooks that run a fake tool must refuse to run as root.
- Keep the file out of any directory an `--undo` removes.

**Lesson (review of #805):** the path and owner of the trusted file must be constants in code, not env vars. A user unit's env can be set with `systemctl --user set-environment`, so an env hook is a bypass that changes no unit file. Tests set module constants through `tests/run-guard-with-anchor.py`; check 22 proves env vars have no effect.
