#!/usr/bin/env bash
# Install the firewall hook as a MANAGED hook (#1617, decision 0144).
# Run as root (gsu-file with a pinned sha256), only after the user's yes:
# it is a security boundary (wiki/plans/security-guard-hooks.md has the
# sudo plan).
#   install-managed-hooks.sh           install
#   install-managed-hooks.sh --undo    remove it again
#   install-managed-hooks.sh --print-pins  show sha256 of the source files
#   install-managed-hooks.sh --dest D  (tests) write under D only
# Files (root:root):
#   /usr/local/lib/claude-firewall/{firewall-pretooluse.py 755, agent_firewall.py 644,
#     quarantine.py 644, fetch-url-safely, summarize-url-quarantined,
#     scan-agent-handoff 755}  (the hook allows safe tools only here)
#   /etc/claude-code/managed-settings.d/50-claude-firewall.json 644
# A drop-in, so an existing managed-settings.json is never touched. The
# hook script lives in a root-owned dir: a user who could edit the
# script could switch the hook off without touching any setting.
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
D=""; UNDO=0; PRINT=0
while [ $# -gt 0 ]; do
  case $1 in
    --dest) D=${2:?}; shift 2 ;;
    --undo) UNDO=1; shift ;;
    --print-pins) PRINT=1; shift ;;
    *) echo "usage: $0 [--undo] [--print-pins] [--dest DIR]" >&2; exit 2 ;;
  esac
done
if [ "$PRINT" != 1 ] && [ -z "$D" ] && [ "$(id -u)" != 0 ]; then echo "run as root (gsu-file)" >&2; exit 1; fi
# as root a planted symlink under --dest would send writes elsewhere
if [ -n "$D" ] && [ "$(id -u)" = 0 ]; then echo "--dest refused as root (test hook)" >&2; exit 2; fi
LIB=$D/usr/local/lib/claude-firewall
DROP=$D/etc/claude-code/managed-settings.d/50-claude-firewall.json
if [ "$UNDO" = 1 ]; then
  rm -f "$DROP"; rm -rf "$LIB"; echo "firewall managed hook removed"; exit 0
fi
# sha256 pins of the source files (the gsu approval pins this script
# only, and the tree is worker-writable). After an approved edit of a
# source file: install-managed-hooks.sh --print-pins, paste below.
PIN_HOOK=08ddac6deb4334eff87b1df13dbbea2840972c5eb7ce6f3414fdf51d2278034a
PIN_LIB=4a3b872125cef0653588c3d33a8027e2ba5218ae147a6a52bd09a149e43d383e
PIN_QUAR=5b07732a9ce561dd1fe5e38a6fc12a7a803a2876e698c1214a5a97c3bee3a9b4
PIN_FETCH=c4332ed89c03eb99899a730f1f56a6f458f82645553b5ba0e6cadcd45c4e6273
PIN_SUM=5efd2b91ce320a78c1948d35f8faddf93114a148ad1570f58f931b12a11bb36c
PIN_SCAN=c7aa6776f0c2b19afc4e5b53b3bb82950ca672e1f1f74acf2f18d5628513207c
PIN_SETTINGS=8c3fdac9685beb99fe77a6bc422770283e23d0f1b7d71070a5ece06e71b5c6f2
# copy each source once into a private staging dir, check the pin on the
# copy, install from the copy (no swap between check and use)
ST=$(mktemp -d); trap 'rm -rf "$ST"' EXIT INT TERM
stage() { # SRC NAME PIN
  if [ -L "$HERE/$1" ] || [ ! -f "$HERE/$1" ]; then
    echo "refused: $HERE/$1 is a symlink or not a file" >&2; exit 1
  fi
  cp "$HERE/$1" "$ST/$2"
  if [ "$PRINT" = 1 ]; then echo "$2 $(sha256sum "$ST/$2" | cut -d' ' -f1)"; return; fi
  if [ "$(sha256sum "$ST/$2" | cut -d' ' -f1)" != "$3" ]; then
    echo "refused: $1 does not match its sha256 pin in this installer" >&2; exit 1
  fi
}
stage hooks/firewall-pretooluse.py hook "$PIN_HOOK"
stage agent_firewall.py lib "$PIN_LIB"
stage quarantine.py quar "$PIN_QUAR"
stage fetch-url-safely fetch "$PIN_FETCH"
stage summarize-url-quarantined sum "$PIN_SUM"
stage scan-agent-handoff scan "$PIN_SCAN"
stage managed-settings-firewall.json settings "$PIN_SETTINGS"
[ "$PRINT" = 1 ] && exit 0
# a directory we write into must be a real dir that nobody else can write
# to (root-owned when live); check before and after creating it
OWN=""; [ -z "$D" ] && OWN="-o root -g root"
safe_dir() {
  if [ -L "$1" ] || { [ -e "$1" ] && [ ! -d "$1" ]; }; then
    echo "refused: $1 is a symlink or not a directory" >&2; exit 1
  fi
  if [ -d "$1" ]; then
    m=$(stat -c %a "$1")
    if [ $((8#$m & 8#022)) -ne 0 ]; then echo "refused: $1 is group/other-writable ($m)" >&2; exit 1; fi
    if [ -z "$D" ] && [ "$(stat -c %u "$1")" != 0 ]; then echo "refused: $1 is not root-owned" >&2; exit 1; fi
  fi
}
for d in "$D/etc/claude-code" "$(dirname "$DROP")" "$D/usr/local/lib" "$LIB"; do safe_dir "$d"; done
# shellcheck disable=SC2086  # OWN is two options
install -d -m 755 $OWN "$D/etc/claude-code" "$(dirname "$DROP")" "$D/usr/local/lib" "$LIB"
for d in "$D/etc/claude-code" "$(dirname "$DROP")" "$LIB"; do safe_dir "$d"; done
install -m 755 "$ST/hook" "$LIB/firewall-pretooluse.py"
install -m 644 "$ST/lib" "$LIB/agent_firewall.py"
install -m 644 "$ST/quar" "$LIB/quarantine.py"
install -m 755 "$ST/fetch" "$LIB/fetch-url-safely"
install -m 755 "$ST/sum" "$LIB/summarize-url-quarantined"
install -m 755 "$ST/scan" "$LIB/scan-agent-handoff"
install -m 644 "$ST/settings" "$DROP"
if [ -z "$D" ]; then
  chown -R root:root "$LIB" "$DROP"
  restorecon -RF "$LIB" "$DROP" || true
fi
echo "firewall managed hook installed"
