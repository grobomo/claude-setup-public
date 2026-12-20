# Plan: setup scripts (fresh server -> working Claude)
<!-- Index: Setup scripts: fresh server -> working Claude -->

Status: parked: the numbered scripts (scripts/0-bootstrap-root.sh, 1-install-prereqs.sh, 2-claude.sh) do not exist; the work went into modules/vps-builder (Ansible, decision 0029), modules/claude/install and howto/set-up-new-vps.md. Audited 2026-12-16. Was: draft. Date: 2026-12-06.
Rebuilds this server on a fresh AlmaLinux 10 VPS, and doubles as disaster recovery
([decision 0006](../decisions/0006-backup-and-disaster-recovery.md)).
Every item comes from the server change log (private wiki).

## Design rules (all phases)

- One script per phase, run in order; each is idempotent (safe to re-run) and has `--check`
  (verify only, no changes).
- Fail fast (`set -euo pipefail`); print PASS/FAIL per step at the end.
- No passwords or keys as arguments; prompts only. Secrets never written to the repo.
- Every new tool vetted first (global rule 6). Pin versions; record checksums.
- Each phase is tested in a fresh AlmaLinux 10 container (podman) before use on a server.

## Making sudo steps easy (for anyone following this)

User request, 2026-12-06: others will run these steps too.
- **One command per sudo phase.** The user types `sh SCRIPT`; the script re-runs itself with
  `sudo` and asks the password once. No `sudo` prefix to remember, no 20 separate commands.
- **All sudo steps grouped** into one script (phase 0 / phase 1), so the password is typed
  once per phase. Steps that need no root run as the user, in other scripts.
- **Preflight before any change:** checks (normal user? sudo works? key installed? enough
  disk?) run first and refuse with a plain message, changing nothing.
- **Show the plan, ask one `yes`,** then apply. Same 38-char boxed style as the client script.
- **Risky steps have an automatic undo** (the SSH trial). Every script has `status` and `undo`.
- **End with a short result block** to paste back to the admin (or Claude).
- **Not chosen:** passwordless sudo for Claude (`NOPASSWD`). Easier, but anything running as
  the user (including a prompt-injected Claude) would become root. Claude asks; the human
  types the password.

## Phase 0: root bootstrap (`scripts/0-bootstrap-root.sh`, run as root, once)

| Step | Notes |
|---|---|
| Apply all updates | 171 pending on this server, 2 critical security |
| Create user, add to `wheel`, set password | Password is for sudo only, not SSH. Steps: [howto](../howto/create-admin-user.md) |
| Install user's public keys into `~user/.ssh/authorized_keys` | Phone key + backup key; mode 700/600 |
| Key-only login: run `enable-ssh-key-only-login.sh` (built 2026-12-06, [repo](https://github.com/USER/ssh-key-login-setup)) | [decision 0008](../decisions/0008-ssh-keys-only.md). Writes `sshd_config.d/01-key-only-login.conf` (read first, so cloud-init cannot override), checks `sshd -T`, 10-minute auto-rollback trial until the user confirms from a new login |

On this existing server: run only the key and hardening steps (user already exists).
Planned ([#8](claude-unix-user.md)): also create a `claude` user, not in wheel, no sudo outside a window.

**Seamless restore after a reinstall or lock-out:** the provider's web console (VNC) gives a
root shell on a freshly reinstalled server. Phase 0 must start from one short command typed
there: download the bootstrap script pinned to a commit, verify its checksum, run it. This
needs a public copy of the scripts (no secrets in them). Then phases 1-4 and the backup restore.

Hardening beyond SSH: [decision 0009](../decisions/0009-hardening-baseline.md) (OpenSCAP CIS, proposed).

## Phase 1: prerequisites (`scripts/1-install-prereqs.sh`, as the user, sudo)

See [install-prereqs plan](install-prereqs.md): updates, git, gh, podman, tmux, tar, man pages,
linger, gh login (bot account, [0004](../decisions/0004-bot-github-account.md)).

## Phase 2: Claude Code and tools (`scripts/2-claude.sh`, as the user, no sudo)

| Step | Notes |
|---|---|
| Install Claude Code | Official installer; read the script first (rule 6) |
| Claude login | Manual, interactive |
| Shell setup | **Append** to the stock `~/.bashrc` (do not replace it); `PATH` uses `$HOME`, not `~` |
| Aliases `cl`, `claude` -> `modules/claude/lock/cl` (`install-lock.sh`) | One-at-a-time lock; tests in `modules/claude/lock/tests/test_lock.sh` |
| `~/.claude/CLAUDE.md`, `settings.json`, skills | From the repo (or restored from backup) |
| reddit-reader | Pinned commit, venv, `requirements.lock` with hashes; `tools/reddit` wrapper |

## Phase 3: GitHub automation (later plan)

Repo, CONTRIBUTING.md, CI, self-hosted runner, hourly sweep timer, heartbeat issue,
dead man's switch ([0001](../decisions/0001-github-issues-workflow.md)). Unattended runs use
`tools/claude-unattended` (lock + 350 MB memory cap).

## Phase 4: backups (later)

See [backup plan](backup-and-recovery.md).

## Open questions for the user

Answered 2026-12-06: phone SSH app is iSH (Alpine Linux on iPhone); provider has VNC;
backup key goes in the user's password manager.
