# Lesson: a tool run via `runuser -l` gets a login PATH, not my session PATH (#890)

`tools/setup-worker-account` step 9 calls `tools/board`, which runs plain `gh`. In a session my PATH has `tools/gh-shim` and `~/.local/bin`. The gsu run (#831) starts the script with `runuser -l`, which builds a fresh login environment, so `gh` was not found: "FileNotFoundError: 'gh'" and "step 9 failed".

- A script that may run under `runuser -l`, `su -`, sudo or systemd must set the PATH it needs itself, not trust the caller's.
- Put the gh shim first and then the directory of the real gh (here `dirname GH_BIN`): the shim only searches PATH for the real gh, so the shim alone is not enough.
- Test with `PATH=/usr/bin:/bin` and a fake tool that records `command -v gh`.
- A fake binary in a test must be executable (`chmod +x`): the shim skips a gh it cannot run.

Check: `bash tests/test_setup_worker_account.sh` has two "step 9 ... (#890)" lines; dropping the PATH line in step 9 makes both fail.
