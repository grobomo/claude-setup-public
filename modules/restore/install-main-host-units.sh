#!/bin/sh
# install-main-host-units.sh: main-host root install for the VPS restore
# (#2146, part of #1728; step 4 of wiki/howto/install-vps-restore.md).
#
#   sh install-main-host-units.sh          install, idempotent
#   sh install-main-host-units.sh --undo   remove the drop-in
#
# Run as root (a gsu-run plan line), after the gsu-file lines of
# wiki/queue/2146.steps pinned ship-backup, the clock job drop-dir and the
# drop-in into /opt/claude-setup. It checks that they are there, installs the
# drop-in clock.service.d/jobs.conf (the tick then runs ship-backup and the
# third-watcher ping), makes the state folders, daemon-reloads and enables
# clock.timer. The deadman and preflight units in modules/restore/units/ are
# VPS user units (%h paths): they are NOT installed here, see
# install-vps-user-units.sh.
# Undo: removes the drop-in and reloads (pinned files and state stay).
# Env (tests): ROOT (prefix for all paths), SYSTEMCTL, REPO (the clone).
set -eu
case ${1:-} in
  "") UNDO=0 ;;
  --undo) UNDO=1 ;;
  *) echo "usage: $0 [--undo]" >&2; exit 2 ;;
esac
if [ "$(id -u)" = 0 ]; then
  # gsu runs steps with env -i; never let test hooks redirect a root run.
  [ -z "${ROOT:-}${SYSTEMCTL:-}${REPO:-}" ] || { echo "ROOT/SYSTEMCTL/REPO refused as root" >&2; exit 1; }
else
  [ -n "${ROOT:-}" ] || { echo "Run as root." >&2; exit 1; }
fi
R=${ROOT:-}
SC=${SYSTEMCTL:-systemctl}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=${REPO:-$HERE/../..}
D=$R/etc/systemd/system/clock.service.d
if [ "$UNDO" = 1 ]; then
  rm -f "$D/jobs.conf"
  $SC daemon-reload
  echo "Done: removed $D/jobs.conf"
  exit 0
fi
for f in modules/restore/ship-backup modules/hub/backup.py \
  modules/clock/tick.py modules/clock/jobs.py \
  modules/clock/jobs.d/ship-backup modules/clock/jobs.d/ship-backup.json \
  modules/clock/jobs.d/third-watcher-ping modules/clock/jobs.d/third-watcher-ping.json \
  modules/deadman/third-watcher-ping modules/clock/clock.service.d/jobs.conf; do
  [ -f "$REPO/$f" ] || { echo "missing $REPO/$f (run the gsu-file lines first)" >&2; exit 1; }
done
for f in modules/restore/ship-backup modules/clock/jobs.d/ship-backup \
  modules/clock/jobs.d/third-watcher-ping modules/deadman/third-watcher-ping; do
  [ -x "$REPO/$f" ] || { echo "not executable: $REPO/$f" >&2; exit 1; }
done
install -d -m 0755 "$D" "$R/var/lib/clock"
install -d -m 0755 "$R/var/lib/clock/jobs"
install -d -m 0700 "$R/var/lib/clock/ship-backup"
install -m 0644 "$REPO/modules/clock/clock.service.d/jobs.conf" "$D/jobs.conf"
$SC daemon-reload
$SC enable --now clock.timer
if [ ! -f "$R/etc/clock/jobs.env" ]; then
  echo "jobs.env missing: ship-backup will fail each tick until it exists ($R/etc/clock/jobs.env)"
fi
echo "Done: installed $D/jobs.conf; host values go in /etc/clock/jobs.env (0600)"
