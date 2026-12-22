#!/usr/bin/env bash
# Install the VPS user units (#2093): deadman-check (1 min) and the daily
# restore preflight with its failure alert. Run as the VPS user (no root).
#   install-vps-user-units.sh          install, idempotent
#   install-vps-user-units.sh --undo   disable and remove
# Needs linger (user timers run without a login). It never runs root
# commands: if linger is off it prints the one root line and exits 1.
# Env (tests): UNITS_SRC, UNIT_DIR (default ~/.config/systemd/user).
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
SRC=${UNITS_SRC:-$HERE/units}
DEST=${UNIT_DIR:-$HOME/.config/systemd/user}
ENVDIR=$HOME/.config/claude-vps
TIMERS="deadman-check.timer restore-preflight.timer"
FILES="deadman-check.service deadman-check.timer restore-preflight.service restore-preflight.timer restore-preflight-failed.service"
case ${1:-} in
  "") UNDO=0 ;;
  --undo) UNDO=1 ;;
  *) echo "usage: $0 [--undo]" >&2; exit 2 ;;
esac
if [ "$UNDO" = 1 ]; then
  for t in $TIMERS; do systemctl --user disable --now "$t" || true; done
  for f in $FILES; do rm -f "$DEST/$f"; done
  systemctl --user daemon-reload
  echo "removed: $FILES"; exit 0
fi
U=$(id -un)
if [ "$(loginctl show-user "$U" -p Linger --value 2>/dev/null)" != yes ]; then
  echo "linger is off for $U. Ask a root user to run once:" >&2
  echo "  loginctl enable-linger $U" >&2
  exit 1
fi
for f in $FILES; do [ -f "$SRC/$f" ] || { echo "missing $SRC/$f" >&2; exit 1; }; done
mkdir -p "$DEST"
for f in $FILES; do install -m 0644 "$SRC/$f" "$DEST/$f"; done
systemctl --user daemon-reload
for t in $TIMERS; do systemctl --user enable --now "$t"; done
echo "installed. Put secrets in $ENVDIR/deadman.env and restore.env (mode 0600; optional files)."
