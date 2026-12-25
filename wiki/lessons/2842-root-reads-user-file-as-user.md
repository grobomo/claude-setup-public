# Lesson: a root step that reads a user's file should find the user from root-owned config and read the file as that user (#2842)
Topics: security gsu

- gsu steps run under `env -i` (modules/claude/gsu-run/claude-sudo-window.sh), so `SUDO_USER` is not set; the script takes `PLANUSER` from `/etc/claude-sudo-window.conf` instead, and no account name goes in a public steps file.
- `runuser -u PLANUSER -- cat FILE` reads with the user's rights, so a swapped-in symlink to a root-only file just fails instead of leaking it into the output file.
- A strict key list plus per-key value patterns turns a free-form env file into data only: a key a job later runs (DEADMAN_SUBS_SEND_CMD) can never enter by this path.
