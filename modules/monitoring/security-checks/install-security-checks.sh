#!/bin/sh
# deploy-rerun: run
# install-security-checks.sh: install the folded daily security timer and
# switch off the old timers (four, plus renew-server-cert #1948) it replaces (#1863). Run as your normal
# user. Safe to re-run. The per-job installers still write the env files.
# Undo: systemctl --user disable --now security-checks.timer
set -eu
case "${1:-}" in --dry-run) echo "(dry run: would install security-checks.timer; nothing changed)"; exit 0 ;; esac
[ "$(id -u)" != 0 ] || { echo "Run as your normal user."; exit 1; }
HERE=$(cd "$(dirname "$0")" && pwd)
U=$HOME/.config/systemd/user; mkdir -p "$U"
cp "$HERE/security-checks.service" "$HERE/security-checks-failed.service" \
  "$HERE/security-checks.timer" "$U/"
for old in check-cloud-cert-expiry check-repo-fingerprints \
  check-token-inventory scan-all-repos-for-leaks renew-server-cert; do
  systemctl --user disable --now "$old.timer" >/dev/null 2>&1 || true
  rm -f "$U/$old.timer" "$U/$old.service"
done
systemctl --user daemon-reload
systemctl --user enable --now security-checks.timer >/dev/null
systemctl --user list-timers security-checks.timer --no-pager | head -2
