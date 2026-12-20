# Plan: install Claude Code from the signed package repo, native as fallback
<!-- Index: Claude Code from the signed package repo -->

Date: 2026-12-07. Status: done (install-claude-code.sh does the claude-native rename + DISABLE_AUTOUPDATER=1 itself, #878). LIVE on this server 2026-12-08 (package 2.1.332; native kept as claude-native, auto-update off). Card #40. User (2026-12-07):
"dnf repo is fine but keep claude.ai install as backup. same for ubuntu
and other OSes, try default packages first then fall back to claude.ai
install". Supersedes the install part of plans/claude-code-install.md.

## Source (read 2026-12-07)
https://code.claude.com/docs/en/setup, "Install with Linux package
managers": "Claude Code publishes signed apt, dnf, and apk repositories."
Channels: stable (~1 week old, skips bad releases) and latest.
- dnf: /etc/yum.repos.d/claude-code.repo, baseurl
  https://downloads.claude.ai/claude-code/rpm/stable, gpgcheck=1,
  gpgkey https://downloads.claude.ai/keys/claude-code.asc
- apt: key in /etc/apt/keyrings/claude-code.asc, line
  `deb [signed-by=...] https://downloads.claude.ai/claude-code/apt/stable stable main`
- apk: key /etc/apk/keys/claude-code.rsa.pub, repo .../apk/stable
- Fingerprint (docs): 31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE, the
  same key our manifest check already pins.
- Package installs do not auto-update; upgrade is manual
  (`dnf upgrade claude-code`).

## Design: install-claude-code.sh (modules/claude/install/)
1. Detect the OS from /etc/os-release (ID, ID_LIKE): dnf family
   (fedora, rhel, centos, almalinux, rocky), apt family (debian,
   ubuntu), alpine. Anything else: fallback.
2. Package path: download the key to a temp file, check the fingerprint
   with gpg BEFORE trusting it (refuse on mismatch), then add the repo
   and install `claude-code` (stable channel; `--channel latest`).
3. Fallback (package path failed or OS unknown): download
   https://claude.ai/install.sh to a file (never piped), log its sha256,
   run it, then verify the binary with verify-claude-code-install.sh.
4. Always end with `claude --version` and say which path was used.
5. Needs root for the package path (sudo window on this server).

## Updates
Weekly maintenance job: `dnf upgrade claude-code` (runs while Claude is
stopped, like other dnf work, because dnf needs the RAM).

## This server (switch-over)
- Today: native install in ~/.local/bin (auto-updates).
- After: package at /usr/bin/claude. ~/.local/bin is first in PATH, so
  the native launcher would still win. Proposal: keep the native
  install on disk as the backup, renamed launcher `claude-native`,
  auto-update off; `claude` = the package.

Decided 2026-12-07 (Claude; reversible, user's earlier wish "keep
claude.ai install as backup"): yes. After the package install, the
native launcher becomes ~/.local/bin/claude-native and its auto-update
is turned off. HOW to turn it off for the native copy only is not yet
checked in the docs (setup page, "auto-updates" section): verify before
doing it. Undo: rename back.

## How it runs here
Maintenance job `claude-code` (run-maintenance-while-claude-stopped.sh
v2): waits until no Claude runs (lock AND no claude process: v1 only
checked the lock), runs install-claude-code.sh as root with
SUDO_USER=the user, so a native fallback installs for the user.

## Risk: RAM
dnf inside test containers needs a lot of RAM; two Claudes already
froze this 452 MB server once. So: logic tests use stub package
managers (no containers); one real container test at a time for apk
and apt with `--memory 200m`; the real dnf install runs as a
maintenance job with Claude stopped.

## Tests
OS detection table; fingerprint mismatch refuses; package failure
falls back; unknown OS falls back; installer is saved and hashed, never
piped; break-it for each.

## Done (#878)
- install-claude-code.sh now does the switch-over steps done by hand
  today: rename the native launcher to claude-native and set
  DISABLE_AUTOUPDATER=1 in the user settings (changelog row: planned).
