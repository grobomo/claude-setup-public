#!/bin/sh
# enable-pain-scorer.sh: enable the installed pain-scorer timer
# (#3635, part of #1728). Run install-pain-scorer.sh first: it
# copies the unit files but does not enable them.
#
# Usage (as root): sh enable-pain-scorer.sh
# Runs: systemctl daemon-reload; systemctl enable --now pain-scorer.timer
# Exit 2: not root, or a unit file is missing or a symlink.
# Env (tests): PAIN_SCORER_ROOT (path prefix; lets non-root run).
set -eu
R=${PAIN_SCORER_ROOT:-}
if [ -z "$R" ] && [ "$(id -u)" != 0 ]; then
  echo "enable-pain-scorer.sh: must run as root" >&2
  exit 2
fi
D=$R/etc/systemd/system
for f in pain-scorer.timer pain-scorer.service; do
  if [ -L "$D/$f" ]; then
    echo "refused: $D/$f is a symlink" >&2
    exit 2
  fi
  if [ ! -f "$D/$f" ]; then
    echo "missing $D/$f: run install-pain-scorer.sh first" >&2
    exit 2
  fi
done
systemctl daemon-reload
systemctl enable --now pain-scorer.timer
echo "pain-scorer.timer enabled"
