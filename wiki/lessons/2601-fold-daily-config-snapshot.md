# Lesson: when folding a unit into a clock job, carry over its EnvironmentFile too (#2601)
Topics: clock systemd

The old save-personal-configs.service loaded `SNAPSHOT_REPO` from `~/.config/claude-setup/snapshot.env` via `EnvironmentFile=`. A clock job runs a plain script, so a fold that copies only `ExecStart` would run with no repo and fail every night ("Need --repo"). The job now sources the file with `set -a` and the test proves the value reaches the script with a fake HOME. Also check lists that name the unit (switch-claude-user.sh UNITS): a guard test refuses retired timers there.
