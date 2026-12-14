#!/bin/sh
# install-sshd-accepted-copy.sh: root unit that copies only sshd
# "Accepted" lines to a file USER can read (#370, decision 0060).
#
# Usage (as root, e.g. a gsu-run plan line):
#   sh install-sshd-accepted-copy.sh USER
# Makes /var/lib/claude-sshd-accepted (root:USER's group, 2750),
# installs the copier to /usr/local/lib/claude-setup, installs and
# starts a 30 s timer. Safe to re-run.
# Undo: systemctl disable --now copy-sshd-accepted.timer
#       rm /etc/systemd/system/copy-sshd-accepted.*
# Env (tests): ROOT (prefix for all paths), SYSTEMCTL.
set -eu
U=${1:-}
[ -n "$U" ] || { echo "Usage: $0 USER" >&2; exit 2; }
id -u "$U" >/dev/null 2>&1 || { echo "No such user: $U" >&2; exit 1; }
[ "$(id -u)" = 0 ] || [ -n "${ROOT:-}" ] || { echo "Run as root." >&2; exit 1; }
R=${ROOT:-}
SC=${SYSTEMCTL:-systemctl}
HERE=$(cd "$(dirname "$0")" && pwd)
D=$R/var/lib/claude-sshd-accepted
L=$R/usr/local/lib/claude-setup
S=$R/etc/systemd/system
G=$(id -gn "$U")
mkdir -p "$D" "$L" "$S"
chmod 2750 "$D"
[ -n "${ROOT:-}" ] || chgrp "$G" "$D"
chmod 2750 "$D"
install -m 0755 "$HERE/copy-sshd-accepted.py" "$L/"
install -m 0644 "$HERE/copy-sshd-accepted.service" \
  "$HERE/copy-sshd-accepted.timer" "$S/"
$SC daemon-reload
$SC enable --now copy-sshd-accepted.timer
$SC start copy-sshd-accepted.service
echo "Done: $U can read $D/accepted.jsonl"
