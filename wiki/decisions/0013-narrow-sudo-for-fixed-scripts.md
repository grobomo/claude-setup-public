# 0013 Passwordless sudo for a few fixed, root-owned scripts only
<!-- Index: 0013 Passwordless sudo for a few fixed scripts (proposed) -->

Date: 2026-12-06. Status: **proposed** (security boundary: user decides). Options B and D can be combined. Amends 0002,
which rejected passwordless sudo for the whole user; that rejection stands.

## Context

The user put Claude in charge of updates, reboots and hardening ("if you need to reboot
thats fine"), but Claude has no sudo, so every root step waits for the user.

## Options

- A: user runs every root step (today). Safe, slow; work stalls while the user is away.
- **B (proposed): sudoers entry allowing only exact commands without a password**, e.g.
  `/usr/local/sbin/claude-apply-updates`, `/usr/local/sbin/claude-scan-cis`,
  `/usr/local/sbin/claude-reboot`. The scripts are root-owned copies (Claude cannot edit
  them), take no free-form arguments, and log every run.
- **D (user idea, 2026-12-06): time-boxed full sudo.** The user runs one command with
  the password; it writes `/etc/sudoers.d/90-claude-temp` (passwordless, all commands) and
  schedules its own removal after N minutes with `systemd-run --on-active` (the same
  self-undo pattern as the SSH key-only trial). Hard stop, no matter how often it is used.
  - Rejected variant: `timestamp_type=global` + `sudo -v`. Per sudoers(5) (upstream
    source, read 2026-12-06), "global" means "A single time stamp record is used for all of
    a user's login sessions, regardless of the terminal or parent process ID": every
    process of the user gets root, and whether use extends the window is **UNVERIFIED**.
  - Honest limit: a time box limits *when*, not *what*. During the window Claude is root
    and could leave lasting changes (a new key, a sudoers file). So: no web or Reddit
    reading during a window (prompt-injection risk); every sudo command is logged by sudo
    to the journal; after the window, an automatic check lists sudoers files and
    `~/.ssh/authorized_keys` changes and reports them.
- C: full passwordless sudo. Rejected (0002): anything running as the user gets root.

## Why B

Least privilege: Claude gets exactly the actions the user already approved, nothing more.
The real risk is a script that can be tricked (arguments, environment, files it reads that
the user can write); each one gets a review for that before it is added.

## Before adopting

- Review each script for injection paths; `sudo -l` shows exactly what is allowed.
- Test: allowed command works; anything else still asks for a password; editing the
  repo copy does not change what runs as root.
- Undo: delete one file in `/etc/sudoers.d/`.
