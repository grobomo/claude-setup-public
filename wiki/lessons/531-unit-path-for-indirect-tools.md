# Lesson: a systemd unit needs ~/.local/bin on PATH even when it never calls gh itself, if anything it runs does (#531)

The health runner's unit only runs `python3 run-health-checks.py`, so it looked like it needed no PATH. But a failing check opens a card through `tools/board`, which runs `gh` by bare name, and `gh` is in `~/.local/bin`. the user manager PATH is distro-set and here lacks `~/.local/bin` (`man systemd.exec`, section "ENVIRONMENT VARIABLES IN SPAWNED PROCESSES"; `systemctl --user show-environment` on this server), so every card failed with "gh: not found" and the failure only showed when a check went red. Nine other units in `modules/` already carry `Environment=PATH=%h/.local/bin:/usr/local/bin:/usr/bin:/bin` for the same reason (PR 335 for the gsu watcher).

Rule: for any new user unit, follow the call chain to the leaves (helper scripts, tools/*), not just ExecStart. If any leaf runs a tool from `~/.local/bin`, add the PATH line and a test that asserts it.

Check: `grep -L 'Environment=PATH' modules/*/*/*.service` lists units without the line; for each, confirm nothing in its chain needs `~/.local/bin`.
