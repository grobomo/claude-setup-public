#!/bin/sh
# install-pain-scorer.sh: root install of the pain scorer drafts
# (#3107, part of #1728). Not run by CI; a later gsu card applies it.
#
# Usage (as root): sh install-pain-scorer.sh
# Copies scorer/pain-scorer.sysusers.conf -> /etc/sysusers.d/pain-scorer.conf
#         scorer/pain-scorer.tmpfiles.conf -> /etc/tmpfiles.d/pain-scorer.conf
#         scorer/pain-scorer.service -> /etc/systemd/system/ (all 0644,
# root-owned), then creates the user and state dir. Does not enable
# or start the unit. Safe to re-run.
# Env (tests): ROOT (path prefix), SKIP_APPLY=1 (copy only).
set -eu
if [ "$(id -u)" = 0 ]; then
  [ -z "${ROOT:-}${SKIP_APPLY:-}" ] || { echo "ROOT/SKIP_APPLY refused as root" >&2; exit 1; }
else
  [ -n "${ROOT:-}" ] || { echo "Run as root." >&2; exit 1; }
fi
R=${ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)/scorer
for f in pain-scorer.sysusers.conf pain-scorer.tmpfiles.conf pain-scorer.service; do
  [ -f "$HERE/$f" ] || { echo "Missing $HERE/$f" >&2; exit 1; }
done
mkdir -p "$R/etc/sysusers.d" "$R/etc/tmpfiles.d" "$R/etc/systemd/system"
cp_atomic() { install -m 0644 "$1" "$2.tmp" && mv "$2.tmp" "$2"; }
cp_atomic "$HERE/pain-scorer.sysusers.conf" "$R/etc/sysusers.d/pain-scorer.conf"
cp_atomic "$HERE/pain-scorer.tmpfiles.conf" "$R/etc/tmpfiles.d/pain-scorer.conf"
cp_atomic "$HERE/pain-scorer.service" "$R/etc/systemd/system/pain-scorer.service"
if [ -z "${SKIP_APPLY:-}" ] && [ -z "${ROOT:-}" ]; then
  systemd-sysusers /etc/sysusers.d/pain-scorer.conf
  systemd-tmpfiles --create /etc/tmpfiles.d/pain-scorer.conf
  systemctl daemon-reload
fi
echo "Done: pain-scorer drafts installed (unit not enabled)"
