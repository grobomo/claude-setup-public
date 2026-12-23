# modules/claude/gsu-run/shell

Shell snippets that `install-claude-sudo-window.sh` copies, root-owned, so Claude cannot change them without a gsu run the user approved. Read by the user's interactive shell.

## Parts
- `claude-sudo-window-commands.sh`: defines `gsu [minutes]`, `gsu expire`, `gsu status`, `gsu plan`, `gsu audit` and the old `gsu-status`. Set `CSW_BIN` to use another window binary.
- `user-shortcuts.sh`: the user's short commands, each documented by a `#: NAME  TEXT` line. `cmds` prints them.

## Add a shortcut
Add a function and its `#:` line to `user-shortcuts.sh`. It reaches the shell only after the next install (a gsu run).

## Check
    bash modules/claude/gsu-run/tests/test_gsu_commands.sh
