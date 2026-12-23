# modules/claude/lock

One Claude at a time (the server has RAM for one; decision 0012).

- `cl`: `cl [args]` starts Claude interactively under the lock. Outside tmux
  it wraps itself in tmux session `cl`. If a Claude already runs, it
  says where (`tmux attach -t NAME`). An unattended Claude is stopped
  to make room (the person comes first).
- `claude-unattended`: `claude-unattended [args]`, for timers; skips (exit 75) when the
  lock is taken; runs in its own systemd user scope.
- `install-lock.sh`: `[install|undo]` writes ~/.bashrc.d/claude-setup.sh
  with the aliases `cl` (= `cl --continue`), `claude`, `w` (attach to
  the work session). Old copy goes to ~/.local/state/claude-setup/
  backups/ (never into ~/.bashrc.d: every file there is sourced).
- `bashrc.d/`: the alias template the installer renders (own README).
- `tests/`: `test_lock.sh`.

`tools/cl` and `tools/claude-unattended` are kept as small wrappers so
old paths keep working.

## Tests
    bash tests/test_lock.sh
Private lock and a fake claude (never the real one). Needs a user
systemd session, so GitHub CI runs shellcheck only; tools/run-local-tests runs
the full suite locally.
