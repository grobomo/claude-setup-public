#!/bin/sh
# install-sshd-accepted-copy.sh: root unit that copies only sshd
# "Accepted" lines to a file USER can read (#370, decision 0060).
#
# Usage (as root, e.g. a gsu-run plan line):
#   sh install-sshd-accepted-copy.sh USER
# Makes /var/lib/claude-sshd-accepted (root:USER's group, 2750),
# installs the copier to /usr/local/lib/claude-setup, installs and
# starts the folded 30 s timer login-root-jobs (sshd copy + WireGuard
# snapshot, #1862). Safe to re-run.
# Undo: systemctl disable --now login-root-jobs.timer
#       rm /etc/systemd/system/login-root-jobs*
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
install -m 0755 "$HERE/run-login-jobs" "$L/"
install -m 0644 "$HERE/login-root-jobs.service" \
  "$HERE/login-root-jobs.timer" "$HERE/login-root-jobs-failed.service" "$S/"
# #1862: the WireGuard snapshot job rides the same timer. Install its
# script when the vpn module is next to this one; the job is skipped
# while the script is missing.
W=$HERE/../vpn-login-alert/snapshot-wireguard-handshakes.sh
if [ -f "$W" ]; then
  mkdir -p "$R/usr/local/libexec"
  install -m 0755 "$W" "$R/usr/local/libexec/"
fi
# GROUP may read the snapshot (was a drop-in of wg-handshakes-snapshot).
mkdir -p "$S/login-root-jobs.service.d"
printf '[Service]\nEnvironment=GROUP=%s\n' "$G" \
  > "$S/login-root-jobs.service.d/group.conf"
# #2920: the OnFailure unit runs as USER, so its master-log line goes
# to USER's log (the unit itself needs no root).
mkdir -p "$S/login-root-jobs-failed.service.d"
printf '[Service]\nUser=%s\n' "$U" \
  > "$S/login-root-jobs-failed.service.d/user.conf"
# Old timers (#1862): replaced by the folded one. #2927: also their
# drop-in folders (wg-handshakes-snapshot.service.d was left behind).
for o in copy-sshd-accepted wg-handshakes-snapshot; do
  $SC disable --now "$o.timer" >/dev/null 2>&1 || true
  rm -f "$S/$o.timer" "$S/$o.service"
  rm -rf "$S/$o.service.d"
done
$SC daemon-reload
$SC enable --now login-root-jobs.timer
$SC start login-root-jobs.service
echo "Done: $U can read $D/accepted.jsonl"
