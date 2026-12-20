# 0002 A script installs the prerequisites
<!-- Index: 0002 A script installs the prerequisites -->

Date: 2026-12-05. Status: accepted.

## Context

Decision 0001 needs git, gh, podman, tmux, systemd "linger", and a GitHub login.
Installing them needs sudo, which asks for a password.

We tried running `sudo dnf install ...` from inside Claude Code with the `!` prefix. It failed:

```
sudo: a terminal is required to read the password; either use the -S option to read
from standard input or configure an askpass helper
```

The `!` prefix cannot answer interactive prompts.

## Decision

Write a script that the user runs in a normal SSH terminal. sudo asks for the password
once at the start.

## Why a script instead of typing commands

- **Repeatable.** This project's goal is a repeatable setup for new servers.
- **Records the exact steps**, which we will forget in a few days.
- **Safe to re-run.** It skips steps that are already done.
- **Verifiable.** It ends with a PASS/FAIL check of every step.

## Why the script does not take the password as input

| Option | Problem |
|---|---|
| Command argument | Visible to other processes (`ps`), saved in shell history |
| Environment variable | Readable by the same user's processes via `/proc` |
| Password file | Plain text on disk |
| **sudo prompts once (chosen)** | None. sudo caches the login for a few minutes (default 5, **UNVERIFIED**) |

## Rejected

- Passwordless sudo (`NOPASSWD`) for the user: convenient, but anything running as the
  user, including an unattended Claude, would get full root without a check.
