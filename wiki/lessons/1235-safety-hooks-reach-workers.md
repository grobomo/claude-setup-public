# Lesson: a safety hook in the manager's settings does not protect the workers; add it to setup-worker-account too (#1235)

- What happened: the hook that blocks a plain `systemd-analyze --user verify` was only in the manager's `~/.claude/settings.json`. A worker ran the plain form and broke its own `systemctl --user` for 2 days (#1221).
- Why: each worker account has its own settings file, written by `tools/setup-worker-account`. Hooks installed by a module installer for the manager never reach it.
- Rule: when adding a PreToolUse safety hook, also add it to `setup-worker-account` (copy to `~/.local/bin` with a sha256 check, merge into settings, one `ok` line). Remote workers get it through `login-remote-worker`, which runs the same script.
- Check: `tools/setup-worker-account --check USER` prints `OK   verify hook`.
