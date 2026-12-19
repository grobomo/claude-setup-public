# Plan: verified, pinned Claude Code install (card #40)
<!-- Index: Claude Code install: verified, pinned || #40, method waits on user -->

Status: SUPERSEDED by claude-code-package-install.md (option A chosen; step 1, verify script, built 2026-12-07). Card #40.

## Facts (https://code.claude.com/docs/en/setup , read 2026-12-07)
- Native installer: `install.sh` checks SHA256 from manifest.json,
  not the manifest's GPG signature. Accepts a version (`bash -s VER`).
  Auto-updates in the background (next start uses the new binary).
- Signed dnf repo: `downloads.claude.ai/claude-code/rpm/stable`,
  gpgcheck=1, key fingerprint 31DD DE24 ... 1A7E CACE. Package
  installs do NOT auto-update; `dnf upgrade claude-code` does.
- Settings: `DISABLE_AUTOUPDATER=1` (env in settings.json) stops
  background updates; `autoUpdatesChannel: stable` + `minimumVersion`.

## Step 1 (done 2026-12-07)
verify-claude-code-install.sh: signed manifest + SHA256. Installed
2.1.337 verified.

## Options for new servers (and later this one)
A. dnf repo, stable channel (recommended). Rule 6 prefers distro
   packages: dnf checks every package signature itself, updates come
   with the normal `dnf upgrade` (our updates module, logged), and
   `rpm -V` can re-check files later. Needs sudo once (repo file).
   Cost: binary moves to a system path; ~/.local/bin/claude and the
   `cl` wrapper must point to it; stable lags `latest` by ~1 week.
B. Native installer, pinned version, verified with our script before
   first start; DISABLE_AUTOUPDATER=1; update = install next version
   + verify. No sudo. Cost: our own update routine to maintain.
C. Keep today's setup (native, auto-update) + a daily verify timer
   that alerts if the running binary fails the check. Least change;
   updates still unreviewed for up to a day.

## Proposal
A for new servers (setup script), switch this server in a sudo
window. Until then C (daily verify, no sudo, done by me).
Community check: Reddit not checked (unattended run); to do with
the user present (rule 7).
