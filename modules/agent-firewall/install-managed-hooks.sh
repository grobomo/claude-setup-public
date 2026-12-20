#!/usr/bin/env bash
# Install the firewall hook as a MANAGED hook (#1617, decision 0142).
# Run as root (gsu-file with a pinned sha256), only after the user's yes:
# it is a security boundary (wiki/plans/security-guard-hooks.md has the
# sudo plan).
#   install-managed-hooks.sh           install
#   install-managed-hooks.sh --undo    remove it again
#   install-managed-hooks.sh --dest D  (tests) write under D only
# Files (root:root):
#   /usr/local/lib/claude-firewall/{firewall-pretooluse.py 755, agent_firewall.py 644}
#   /etc/claude-code/managed-settings.d/50-claude-firewall.json 644
# A drop-in, so an existing managed-settings.json is never touched. The
# hook script lives in a root-owned dir: a user who could edit the
# script could switch the hook off without touching any setting.
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
D=""; UNDO=0
while [ $# -gt 0 ]; do
  case $1 in
    --dest) D=${2:?}; shift 2 ;;
    --undo) UNDO=1; shift ;;
    *) echo "usage: $0 [--undo] [--dest DIR]" >&2; exit 2 ;;
  esac
done
if [ -z "$D" ] && [ "$(id -u)" != 0 ]; then echo "run as root (gsu-file)" >&2; exit 1; fi
# as root a planted symlink under --dest would send writes elsewhere
if [ -n "$D" ] && [ "$(id -u)" = 0 ]; then echo "--dest refused as root (test hook)" >&2; exit 2; fi
LIB=$D/usr/local/lib/claude-firewall
DROP=$D/etc/claude-code/managed-settings.d/50-claude-firewall.json
if [ "$UNDO" = 1 ]; then
  rm -f "$DROP"; rm -rf "$LIB"; echo "firewall managed hook removed"; exit 0
fi
for f in hooks/firewall-pretooluse.py agent_firewall.py managed-settings-firewall.json; do
  if [ -L "$HERE/$f" ] || [ ! -f "$HERE/$f" ]; then
    echo "refused: $HERE/$f is a symlink or not a file" >&2; exit 1
  fi
done
mkdir -p "$LIB" "$(dirname "$DROP")"
install -m 755 "$HERE/hooks/firewall-pretooluse.py" "$LIB/firewall-pretooluse.py"
install -m 644 "$HERE/agent_firewall.py" "$LIB/agent_firewall.py"
install -m 644 "$HERE/managed-settings-firewall.json" "$DROP"
if [ -z "$D" ]; then
  chown -R root:root "$LIB" "$DROP"
  restorecon -RF "$LIB" "$DROP" || true
fi
echo "firewall managed hook installed"
