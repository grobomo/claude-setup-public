#!/bin/sh
# install-major-digest.sh: turn on the 08:00/18:00 CT digest (#1153).
# Usage: sh install-major-digest.sh
# Copies the unit files to ~/.config/systemd/user and enables the
# timer. Needs board.env (REPO) and gh logged in. Undo:
#   systemctl --user disable --now major-digest.timer
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$HOME/.config/systemd/user"
cp "$HERE/major-digest.service" "$HERE/major-digest.timer" \
  "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
systemctl --user enable --now major-digest.timer
echo "major digest: timer on"
systemctl --user list-timers major-digest.timer --no-pager || true
