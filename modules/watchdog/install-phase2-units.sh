#!/bin/sh
# install-phase2-units.sh: Phase 2 root install of the clock,
# watchdog and repair-run units (#1969, part of #1728). Steps 2 and 5
# of wiki/howto/install-clock-and-repair-run.md.
#
# Usage (as root, a gsu-run plan line):
#   sh install-phase2-units.sh USER [watchdog]
# Reads the units from its own clone (../clock, ./), puts USER in
# repair-run.service (User=, spool path), makes /var/lib/clock and
# USER's spool (0700), installs the units, enables clock.timer.
# QA notes skip it while its gate is open:
# modules/claude/continuous-work/off-until-units.txt
# watchdog.timer is enabled only with the word "watchdog": before the
# deadman key exists (step 3) its vps-alive check fails every run and
# would spend the 4 repair runs a day on nothing. Safe to re-run.
# Undo: systemctl disable --now clock.timer watchdog.timer
#       rm /etc/systemd/system/{clock,watchdog,repair-run}*
#       systemctl daemon-reload
# Env (tests): ROOT (prefix for all paths), SYSTEMCTL.
set -eu
U=${1:-}
[ -n "$U" ] || { echo "Usage: $0 USER [watchdog]" >&2; exit 2; }
WD=${2:-}
case $WD in ""|watchdog) ;; *) echo "Bad 2nd arg: $WD" >&2; exit 2;; esac
case $U in *[!a-z0-9_-]*) echo "Bad user: $U" >&2; exit 2;; esac
id -u "$U" >/dev/null 2>&1 || { echo "No such user: $U" >&2; exit 1; }
if [ "$(id -u)" = 0 ]; then
  # Second net: gsu runs steps with env -i, but never let test
  # hooks redirect a root run (#1737).
  [ -z "${ROOT:-}${SYSTEMCTL:-}" ] || { echo "ROOT/SYSTEMCTL refused as root" >&2; exit 1; }
else
  [ -n "${ROOT:-}" ] || { echo "Run as root." >&2; exit 1; }
fi
R=${ROOT:-}
SC=${SYSTEMCTL:-systemctl}
HERE=$(cd "$(dirname "$0")" && pwd)
C=$HERE/../clock
S=$R/etc/systemd/system
HOMED=$(getent passwd "$U" | cut -d: -f6)
SP=$R$HOMED/spool
# The spool is in a home the account controls: a symlink there would
# make root chmod/chown its target (#1737). Refuse it, and let root
# never write there: the account itself creates the folder.
[ ! -L "$SP" ] || { echo "Refused: $SP is a symlink" >&2; exit 1; }
mkdir -p "$S" "$R/var/lib/clock"
chmod 0755 "$R/var/lib/clock"
if [ -n "${ROOT:-}" ]; then
  install -d -m 0700 "$SP"
else
  runuser -u "$U" -- install -d -m 0700 "$SP"
fi
install -m 0644 "$C/clock.service" "$C/clock.timer" \
  "$C/clock-failed.service" "$HERE/watchdog.service" \
  "$HERE/watchdog.timer" "$S/"
sed -e "s|^User=claude\$|User=$U|" \
  -e "s|^ReadWritePaths=/home/claude/spool\$|ReadWritePaths=$HOMED/spool|" \
  "$HERE/repair-run.service" > "$S/repair-run.service.tmp"
grep -qx "User=$U" "$S/repair-run.service.tmp" || { echo "User= not set" >&2; exit 1; }
chmod 0644 "$S/repair-run.service.tmp"
mv "$S/repair-run.service.tmp" "$S/repair-run.service"
$SC daemon-reload
$SC enable --now clock.timer
if [ "$WD" = watchdog ]; then
  $SC enable --now watchdog.timer
  echo "Done: clock.timer and watchdog.timer on, repair-run as $U"
else
  echo "Done: clock.timer on; watchdog.timer installed, not enabled"
fi
