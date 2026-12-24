# Lesson: before blaming a systemd unit for a lost login, run the same call in the plain shell (#2718)
Topics: workers deploy-and-services

The spike for #2718 ran `claude -p` in a transient user unit and got "Not logged in". The plain shell said the same: a worker session gets its login from the harness, not from a credentials file, so there is nothing for a unit to inherit. A unit-only test would have blamed the unit. `tools/spike-claude-p-in-unit` therefore runs a baseline first and exits 3 ("not testable") when the shell has no login either. The memory figure from `systemd-run --wait` is still valid in that case.

Also: over ssh or su, `systemd-run --user` fails with "Failed to connect to user scope bus" until `XDG_RUNTIME_DIR=/run/user/UID` is set; the tool sets it.

Check: `bash tests/test_spike_claude_p_in_unit.sh`.
