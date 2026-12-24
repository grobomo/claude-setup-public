# Lesson: a root script that is tested with fakes on PATH should take the inherited PATH only when not root and only with an explicit test flag (#2782)
Topics: security testing

- As root the probe sets a fixed PATH and the real /usr/bin/claude, so a fake systemd-run in a caller's PATH can never run with root (modules/runner/probe-claude-p-system-unit.sh).
- Not as root it refuses unless PROBE_TEST=1, so a by-hand run without sudo fails loudly instead of asking polkit.
- A gsu steps file allows one path and plain arguments per step, so a multi-line sudo recipe (variables, pipes, backslash lines) becomes a pinned script plus one run line (wiki/howto/approval-queue-gsu.md).
