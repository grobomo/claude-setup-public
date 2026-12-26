#!/bin/sh
# install-runner-units-root.sh: root install of runner.service and
# runner.timer (card #3301 "MN" of the #1728 plan; system units per
# #2728). A later gsu card pins this file by hash and runs it.
# Enabling the timer starts no task run until the role's replies
# pair is new: dispatch.py skips it ("pair not new", one_pass).
#
# Usage (as root, a gsu-run plan line):
#   sh install-runner-units-root.sh MANAGER          install, enable
#   sh install-runner-units-root.sh MANAGER --undo   disable, remove
# MANAGER: the account the units run as (decision 0229). Must exist
# with home /home/MANAGER. Drafts are read only from this folder;
# USER is replaced as a whole word (as install-runner-units.sh does).
# Exit: 0 done; 1 refused (draft, symlink, not root); 2 bad use.
# Env (tests, refused as root): ROOT (path prefix), SYSTEMCTL.
set -eu
M=${1:-}
MODE=${2:-}
case $MODE in ""|--undo) ;; *) echo "Usage: $0 MANAGER [--undo]" >&2; exit 2;; esac
[ $# -le 2 ] || { echo "Usage: $0 MANAGER [--undo]" >&2; exit 2; }
if [ "$(id -u)" = 0 ]; then
  # gsu runs steps with env -i; never let test hooks redirect a root run (#1737).
  [ -z "${ROOT:-}${SYSTEMCTL:-}" ] || { echo "ROOT/SYSTEMCTL refused as root" >&2; exit 1; }
  PATH=/usr/bin:/usr/sbin:/bin:/sbin
  export PATH
else
  [ -n "${ROOT:-}" ] || { echo "Run as root." >&2; exit 1; }
fi
# The name goes into sed and unit files: a strict shape first.
printf '%s\n' "$M" | grep -qx '[a-z_][a-z0-9_-]*' \
  || { echo "refuse: bad MANAGER name" >&2; exit 2; }
pw=$(getent passwd "$M") || { echo "refuse: no account $M" >&2; exit 2; }
home=$(printf '%s\n' "$pw" | cut -d: -f6)
[ "$home" = "/home/$M" ] || { echo "refuse: home of $M is not /home/$M" >&2; exit 2; }
R=${ROOT:-}
SC=${SYSTEMCTL:-systemctl}
HERE=$(cd "$(dirname "$0")" && pwd)
S=$R/etc/systemd/system
for u in runner.service runner.timer; do
  [ ! -L "$S/$u" ] || { echo "refuse: $S/$u is a symlink" >&2; exit 1; }
done
if [ "$MODE" = --undo ]; then
  $SC disable --now runner.timer || true
  $SC stop runner.service || true
  rm -f "$S/runner.service" "$S/runner.timer"
  $SC daemon-reload
  echo "Done: runner.service and runner.timer removed"
  exit 0
fi
svc=$HERE/runner.service.draft
tmr=$HERE/runner.timer.draft
for f in "$svc" "$tmr"; do
  [ -f "$f" ] || { echo "refuse: missing $f" >&2; exit 1; }
done
grep -qx 'KillMode=process' "$svc" \
  || { echo "refuse: $svc lacks KillMode=process" >&2; exit 1; }
mkdir -p "$S"
t1=$(mktemp "$S/.runner.service.XXXXXX")
t2=$(mktemp "$S/.runner.timer.XXXXXX")
trap 'rm -f "$t1" "$t2"' EXIT
sed "s/\bUSER\b/$M/g" "$svc" > "$t1"
sed "s/\bUSER\b/$M/g" "$tmr" > "$t2"
if grep -qw USER "$t1" "$t2"; then
  echo "refuse: USER left after render" >&2; exit 1
fi
chmod 0644 "$t1" "$t2"
if [ "$(id -u)" = 0 ]; then chown root:root "$t1" "$t2"; fi
# Rename in the same folder: never a half-written unit.
mv "$t1" "$S/runner.service"
mv "$t2" "$S/runner.timer"
$SC daemon-reload
$SC enable --now runner.timer
$SC show -p KillMode runner.service
$SC is-active runner.timer || true
echo "Done: runner units installed, runner.timer enabled"
