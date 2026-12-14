# Lesson: a tmux session inherits the server's environment, not the caller's (#308)

`tmux new-session` and `respawn-pane` run the command with the environment of the tmux SERVER (plus the few `update-environment` vars such as DISPLAY, see `man tmux`), not that of the script that called tmux. The watchdog exported XDG_RUNTIME_DIR itself, but the server had been born in a bare `sudo -iu` shell, so the new Claude had none and `systemctl --user` failed. Fix: pass the vars per call with `-e VAR=value` (tmux 3.4).

Why the first tests passed: they started a fresh server from the script, which does inherit the caller. The test must create the server bare first, then run the script. And for `respawn-pane`, the old session must be bare too: a session made with `-e` keeps those vars, so a respawn test on it proves nothing (the mutation run showed this).

Check: start a server with `env -i tmux -L x new-session -d sleep 600`, run the script, read the pane env.
