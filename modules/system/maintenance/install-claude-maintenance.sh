#!/bin/sh
# install-claude-maintenance.sh v2
# Copies the maintenance runner and its job scripts to a root-owned
# folder (default /usr/local/lib/claude-maint), so what a sudo window
# approved cannot be changed by the normal user afterwards.
# Usage: sudo sh install-claude-maintenance.sh   (re-run after updates)
# Env (tests): JOBDIR.
set -eu
[ "$(id -u)" = 0 ] || { echo "Run as root: sudo sh $0"; exit 1; }
M=$(cd "$(dirname "$0")/../.." && pwd)
D=${JOBDIR:-/usr/local/lib/claude-maint}
install -d -o root -g root -m 755 "$D"
for f in system/maintenance/run-maintenance-while-claude-stopped.sh \
         system/updates/apply-system-updates.sh \
         system/packages/install-dev-tools.sh \
         system/packages/install-podman-and-man-pages.sh \
         hardening/openscap/scan-cis-compliance.sh \
         claude/install/install-claude-code.sh \
         claude/install/verify-claude-code-install.sh; do
  install -o root -g root -m 755 "$M/$f" "$D/"
done
echo "installed to $D:"; (cd "$D" && sha256sum ./*.sh)
