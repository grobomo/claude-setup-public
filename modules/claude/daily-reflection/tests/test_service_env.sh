#!/bin/sh
# #745: the unit loads board.env (optional, "-") so the timer
# run gets PUBLIC_REPO. Text check only, no systemd.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
if grep -q '^EnvironmentFile=-%h/.config/claude-setup/board.env$' \
    "$D/daily-reflection.service"; then
  echo "ok   unit loads optional board.env"
else
  echo "FAIL unit lacks EnvironmentFile=-...board.env"
  exit 1
fi
