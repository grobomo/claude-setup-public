#!/bin/sh
# install-claude-maintenance.sh v2
# Copies the maintenance runner and its job scripts to a root-owned
# folder (default /usr/local/lib/claude-maint), so what a gsu run
# approved cannot be changed by the normal user afterwards.
# Usage: sudo sh install-claude-maintenance.sh   (re-run after updates)
# Env (tests): JOBDIR.
# installed-copies: --check-copies (#898): needs no root (the folder is
#   world-readable). Prints "DEST differs from SRC" or "DEST missing" per
#   stale script and exits 1; folder not installed = fine. Run hourly by
#   check-installed-copies.sh. A stale copy here runs as root.
set -eu
M=$(cd "$(dirname "$0")/../.." && pwd)
D=${JOBDIR:-/usr/local/lib/claude-maint}
FILES="system/maintenance/run-maintenance-while-claude-stopped.sh
system/maintenance/start-maintenance-detached.sh
system/updates/apply-system-updates.sh
system/packages/install-dev-tools.sh
system/packages/install-podman-and-man-pages.sh
hardening/openscap/scan-cis-compliance.sh
claude/install/install-claude-code.sh
claude/install/verify-claude-code-install.sh"
if [ "${1:-}" = --check-copies ]; then
  [ -d "$D" ] || exit 0
  rc=0
  for f in $FILES; do
    b=${f##*/}
    if [ ! -f "$D/$b" ]; then echo "$D/$b missing (source $f)"; rc=1
    elif ! cmp -s "$M/$f" "$D/$b"; then echo "$D/$b differs from $M/$f"; rc=1; fi
  done
  exit $rc
fi
[ "$(id -u)" = 0 ] || { echo "Run as root: sudo sh $0"; exit 1; }
install -d -o root -g root -m 755 "$D"
for f in $FILES; do
  install -o root -g root -m 755 "$M/$f" "$D/"
done
echo "installed to $D:"; (cd "$D" && sha256sum ./*.sh)
