#!/usr/bin/env bash
# Install the security guard root scan (#258 phase 3). Run as root
# (gsu-file with a pinned sha256; never by hand without a sudo plan).
#   install-root-scan.sh           install + enable timer + load rules
#   install-root-scan.sh --undo    remove all of it again
#   install-root-scan.sh --dest D  (tests) copy files under D only
# Installed as /usr/local/sbin/claude-install-root-scan (#1052, queue
# card #1043) it reads its 4 files from the fixed folder FIXED below,
# put there by pinned gsu-file steps (wiki/queue/1043.steps). From the
# repo it reads the files next to itself.
# Files: /usr/local/sbin/claude-guard-root-scan (root 755),
# /etc/systemd/system/claude-guard-root-scan.{service,timer},
# /etc/audit/rules.d/claude-guard.rules, /var/lib/claude-guard.
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
FIXED=/usr/local/share/claude-guard
FILES="claude-guard-root-scan.py claude-guard-root-scan.service
  claude-guard-root-scan.timer claude-guard.rules"

# Where the 4 files come from: the fixed root-owned folder when this
# script runs from /usr/local/sbin, else its own folder. No env var or
# flag can change it.
src_dir() { if [ "$1" = /usr/local/sbin ]; then echo "$FIXED"; else echo "$1"; fi; }

# Refuse a source that is a symlink or not a regular file (a planted
# link would make root copy another file). The fixed folder itself
# must not be a symlink either.
check_sources() {
  local f
  if [ -L "$1" ]; then echo "refused: $1 is a symlink" >&2; return 1; fi
  for f in $FILES; do
    if [ -L "$1/$f" ] || [ ! -f "$1/$f" ]; then
      echo "refused: $1/$f is a symlink or not a file" >&2; return 1
    fi
  done
}

# --dest is a test hook. As root, `rm -rf "$D/var/lib/..."` with a
# planted symlink in D would delete outside D: never honor it as root.
refuse_dest_as_root() { [ "$1" = 0 ]; }

main() {
  D=""; UNDO=0
  while [ $# -gt 0 ]; do
    case $1 in
      --dest) D=${2:?}; shift 2 ;;
      --undo) UNDO=1; shift ;;
      *) echo "usage: $0 [--undo] [--dest DIR]" >&2; exit 2 ;;
    esac
  done
  live() { [ -z "$D" ]; }
  if ! live && refuse_dest_as_root "$(id -u)"; then
    echo "--dest refused as root (test hook)" >&2; exit 2
  fi
  if live && [ "$(id -u)" != 0 ]; then
    echo "run as root (gsu-file)" >&2; exit 1
  fi
  SB=$D/usr/local/sbin/claude-guard-root-scan
  UD=$D/etc/systemd/system
  RU=$D/etc/audit/rules.d/claude-guard.rules
  if [ "$UNDO" = 1 ]; then
    if live; then systemctl disable --now claude-guard-root-scan.timer || true; fi
    rm -f "$SB" "$UD"/claude-guard-root-scan.service \
      "$UD"/claude-guard-root-scan.timer "$RU"
    rm -rf "$D/var/lib/claude-guard"
    if live; then systemctl daemon-reload; augenrules --load; fi
    echo "root scan removed"; return 0
  fi
  S=$(src_dir "$HERE")
  check_sources "$S" || exit 1
  mkdir -p "$(dirname "$SB")" "$UD" "$(dirname "$RU")"
  install -m 755 "$S/claude-guard-root-scan.py" "$SB"
  install -m 644 "$S/claude-guard-root-scan.service" \
    "$S/claude-guard-root-scan.timer" "$UD/"
  install -m 640 "$S/claude-guard.rules" "$RU"
  if live; then
    chown root:root "$SB" "$UD"/claude-guard-root-scan.* "$RU"
    restorecon -F "$SB" "$UD"/claude-guard-root-scan.* "$RU" || true
    augenrules --load
    systemctl daemon-reload
    systemctl enable --now claude-guard-root-scan.timer
    systemctl start claude-guard-root-scan.service
    ls -l /var/lib/claude-guard/root-scan.json
  fi
  echo "root scan installed"
}

# sourced by the tests for refuse_dest_as_root: do not run main
if [ "${BASH_SOURCE[0]}" = "$0" ]; then main "$@"; fi
