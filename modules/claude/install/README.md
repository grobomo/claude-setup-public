# modules/claude/install

Check that the installed Claude Code binary is exactly what Anthropic
released (card #40).

## verify-claude-code-install.sh
    V=verify-claude-code-install.sh
    sh $V
    sh $V FILE VER

The first form checks the `claude` on PATH; the second any binary + version.

What it checks (official steps, "Binary integrity and code signing",
https://code.claude.com/docs/en/setup ):
1. The release key's fingerprint equals the one in the docs
   (31DD DE24 DDFA B679 F42D 7BD2 BAA9 29FF 1A7E CACE).
2. `manifest.json` for that version has a good signature by that key.
3. The binary's SHA256 equals the manifest entry for this platform
   (linux-x64, linux-arm64, -musl variants, darwin-*).

It installs nothing, uses a throwaway GPG home (your keyring is not
touched), and needs gpg, curl, sha256sum, python3. Exit 0 verified,
1 not verified (mismatch), 2 usage, 3 download failed. Signed manifests exist from 2.1.89 on.

Why not trust install.sh alone: it checks the SHA256 but not the
manifest's GPG signature (read 2026-12-07), so a tampered download
server could serve a matching pair.

## Daily check (health check, #1870)
It was a user timer; it is now the `claude-code-verify` line in
modules/monitoring/health-checks/checks.conf (every 24h, card on
failure). `sh install-claude-code-verify.sh` only removes the old
timer. The check runs check-claude-code-daily.sh once a day
(auto-updates swap the binary). Verified: stamp in
~/.local/state/claude-setup/claude-code-verified. Mismatch: an
`ALERT-claude-binary` file that every session start shows until it is
checked and deleted. Download failure: log line only.

If the alert appears: do not restart Claude; run the verify script by
hand; compare with a fresh download on another machine; reinstall a
verified version.

## install-claude-code.sh

Installs Claude Code the preferred way for the OS, with a fallback
(plan: wiki/plans/claude-code-package-install.md, card #40):

1. dnf (Fedora/RHEL/AlmaLinux/Rocky), apt (Debian/Ubuntu) or apk
   (Alpine): Anthropic's signed repository, stable channel. The signing
   key's fingerprint is checked before it is trusted; a mismatch stops
   the install (exit 4) with no fallback.
2. Otherwise (unknown OS, not root, or the package install failed): the
   claude.ai native installer, saved to a file and hashed (never piped),
   then checked with verify-claude-code-install.sh.

First time:

    I=install-claude-code.sh
    sudo sh $I
    sudo sh $I --channel latest
    sh $I --native

After a package install, a leftover native copy at ~/.local/bin/claude is
renamed claude-native (so it cannot win in PATH) and DISABLE_AUTOUPDATER=1
is added to ~/.claude/settings.json env if absent. Safe to rerun; `--native`
does neither.

Package installs do not auto-update: `sudo dnf upgrade claude-code`
(or apt/apk).

## Parts

- `verify-claude-code-install.sh`: checks the installed binary against Anthropic's signed manifest.
- `install-claude-code.sh`: installs Claude Code (package first, native installer as fallback).
- `check-claude-code-daily.sh`: the daily verify run by the `claude-code-verify` health check.
- `install-claude-code-verify.sh`: only removes the old daily timer.
- `tests/`: offline tests for the three scripts above.

## Tests

- tests/test_install_claude_code.sh: stub package managers (no root,
  no network, no containers: dnf in a container needs too much RAM here).
  ```
  cd tests
  T=test_verify_claude_code_install.sh
  bash $T
  T=test_check_claude_code_daily.sh
  bash $T
  ```
Offline: two throwaway keys, file:// downloads; good release,
changed binary, edited manifest, attacker key, attacker signature,
missing signature, wrong platform. CI: AlmaLinux, Debian, Alpine.
