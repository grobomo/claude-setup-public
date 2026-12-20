# Plan: install prerequisites script
<!-- Index: Install prerequisites script -->

Status: phase 2 built (#1039): `--check` now covers step 1b (`dnf -q check-update`: 0 = PASS, 100 = updates pending, other = dnf error) and step 3 (`man -w sshd_config`), and step 2b runs the dev-tools module (`--dry-run` prints it, `--check` reports its packages). First cut was #1028. All tested without root by `tests/test_install_prereqs.sh` (fakes for dnf, man, rpm, gh, loginctl). Still open: a real-server run of the real mode (needs root, so it is a gsu step for the manager; never tried by a worker). Date: 2026-12-17. Open questions resolved.
Why: see [decision 0002](../decisions/0002-prereqs-script.md).
File (when built): `scripts/install-prereqs.sh`

## Goal

On a fresh AlmaLinux 10 server, install and configure everything decision 0001 needs, in
one run, with one password prompt.

## Design rules

- `set -euo pipefail`: stop at the first error.
- Idempotent: safe to run again; skips steps that are already done.
- Never takes the password as input. Refuses to run as root, and refuses without a terminal.
- `--check` mode: verify only, no changes, no sudo. Claude can run this to confirm the setup.
- Ends with a PASS/FAIL line per step.

## Steps

| # | Step | Command (summary) | Verify with | Source |
|---|---|---|---|---|
| 0 | Preflight: right OS, not root, has a terminal, sudo works | read `/etc/os-release`; `[ -t 0 ]`; `sudo -v` (password prompt) | script exits early with a clear message if not | `cat /etc/os-release` output, 2026-12-05 |
| 1 | Detect dnf 4 vs 5 (the repo-adding syntax differs) | `dnf --version` | prints which one | gh install doc (below) |
| 1b | Apply all updates (171 pending, 2 critical security, found 2026-12-05) | `sudo dnf upgrade -y` | `dnf -q check-update` exits 0 (nothing pending; 100 = pending, `man dnf`) | server change log (private wiki) |
| 2 | Install git, podman, tmux, man pages, config-manager plugin | `sudo dnf install -y git podman tmux tar man-db man-pages 'dnf-command(config-manager)'` (tar: missing from the minimal image, found 2026-12-06) | `rpm -q ...` | `dnf info` output, 2026-12-05 |
| 2b | Install dev tools: EPEL, ShellCheck, gnupg2, git-core (the module keeps its own checks: root, dnf, gpgcheck=1) | `sudo sh modules/system/packages/install-dev-tools.sh` | `rpm -q ShellCheck gnupg2 git-core` | [decision 0018](../decisions/0018-epel-almalinux-altarch.md) |
| 3 | Restore man pages of installed packages we cite | `sudo dnf reinstall -y openssh-server openssh-clients sudo systemd util-linux` | `man -w sshd_config` prints a path | [decision 0003](../decisions/0003-install-man-pages.md) |
| 4 | Add GitHub CLI repo | dnf4: `sudo dnf config-manager --add-repo https://cli.github.com/packages/rpm/gh-cli.repo`; dnf5: `sudo dnf config-manager addrepo --from-repofile=<same URL>` | `dnf repolist` lists gh-cli | https://github.com/cli/cli/blob/trunk/docs/install_linux.md |
| 5 | Install gh. **No `-y`**: script prints the official fingerprints; user compares before accepting the key | `sudo dnf install gh` | `gh --version` | same |
| 6 | Enable linger, so user timers run after logout | `sudo loginctl enable-linger "$USER"` | `loginctl show-user "$USER" -p Linger` = `Linger=yes` | `man loginctl` (after step 3) |
| 7 | Log gh into GitHub (browser device code), no sudo | `gh auth login --hostname github.com --git-protocol https --web --scopes workflow` | `gh auth status` | https://cli.github.com/manual/gh_auth_login |

Steps 2-6 need sudo; step 7 does not. sudo steps run first. If the sudo login expires
mid-script, sudo just asks again (the script runs in a terminal), so the timeout is harmless.

## Answers to earlier open questions (checked 2026-12-05)

- **gh signing-key fingerprints** (install doc, "signed with the following PGP key fingerprints"):
  `2C6106201985B60E6C7AC87323F3D4EA75716059` and
  `7F38BBB59D064DBCB3D84D725612B36462313325`. The script prints these next to the dnf prompt.
- **gh scopes**: the gh manual lists `repo`, `read:org`, `gist` as the minimum for tokens, and
  `--scopes` as "Additional authentication scopes to request". We add `workflow`, which
  "Grants the ability to add and update GitHub Actions workflow files"
  (https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/scopes-for-oauth-apps).
  CI and the dead man's switch are workflow files, so we need it.
- **sudo timeout**: "5 minutes unless overridden by the timestamp_timeout option"
  (https://www.sudo.ws/docs/man/sudoers.man/). We cannot read `/etc/sudoers` (mode 0440,
  root) to check for an override. Harmless either way (see above).
- **Man pages**: yes, see [decision 0003](../decisions/0003-install-man-pages.md).

## Out of scope (separate issues later)

- SSH hardening: key-only login. The SSH log shows constant password-guessing.
- SSH keepalive settings: see [howto](../howto/ssh-disconnects-and-tmux.md).
- The systemd timer and polling script themselves.
