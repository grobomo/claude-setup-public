#!/bin/sh
# install-weekly-report.sh JOB (#1864): turn on one report job in the
# shared weekly-report.timer. Copies the units, writes the enable
# file, removes JOB's old own timer. Safe to re-run.
# Undo one job: install-weekly-report.sh --off JOB (the last job off
# also removes the units).
set -eu
OFF=; [ "${1:-}" = --off ] && { OFF=1; shift; }
J=${1:?usage: install-weekly-report.sh [--off] JOB}
HERE=$(cd "$(dirname "$0")" && pwd)
python3 -I "$HERE/run-weekly-report.py" --list | cut -f1 | grep -qx "$J" \
  || { echo "unknown job: $J" >&2; exit 2; }
U=$HOME/.config/systemd/user
ON=$HOME/.config/claude-setup/weekly-report.d
if [ -n "$OFF" ]; then
  rm -f "$ON/$J"; rmdir "$ON" 2>/dev/null || exit 0
  systemctl --user disable --now weekly-report.timer >/dev/null 2>&1 || true
  rm -f "$U/weekly-report.service" "$U/weekly-report.timer" "$U/weekly-report-failed.service"
  echo "weekly-report: last job off, units removed"; exit 0
fi
mkdir -p "$U" "$HOME/.cache"
# Private config (#2915): folders 700, files 600, whatever the umask.
mkdir -p -m 700 "$HOME/.config/claude-setup" "$ON"
chmod 700 "$HOME/.config/claude-setup" "$ON"
systemctl --user disable --now "$J.timer" >/dev/null 2>&1 || true
rm -f "$U/$J.timer" "$U/$J.service"
cp "$HERE/weekly-report.service" "$HERE/weekly-report.timer" \
  "$HERE/weekly-report-failed.service" "$U/"
: > "$ON/$J"
chmod 600 "$ON"/*
systemctl --user daemon-reload
systemctl --user enable --now weekly-report.timer
echo "weekly-report: job $J on"
