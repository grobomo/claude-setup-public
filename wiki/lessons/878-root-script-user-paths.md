# Lesson: a root script must not touch user-owned paths as root (#878)

`retire_native` ran as root inside the user's home: `mv`, `mkdir -p`, a write to `settings.json.tmp` and a `chown`. The user controls every path there. A symlink as `settings.json` makes the chown hand `/etc/shadow` to the user. A planted `settings.json.tmp` symlink makes root truncate any file (manager review, PR #642).

- Do the whole step as the user: `runuser -u "$SUDO_USER" -- sh script`, the same path the native installer uses. Plain root checks only root's own home. Then no chown is needed.
- Write temp files with `mkstemp` (O_EXCL), never a fixed `name.tmp`; refuse a symlinked target.
- Check: tests 19 to 21 in `test_install_claude_code.sh` (symlinked settings, planted `.tmp`, the runuser call), each with a mutation that fails it.
