#!/bin/bash
# install-export-timer.sh: install the phase 5 events export as a user timer (#2159). No root.
set -e
here=$(dirname "$(readlink -f "$0")")
d=$HOME/.config/systemd/user
mkdir -p "$d"
cp "$here"/units/phase5-export-events.* "$d"/
systemctl --user daemon-reload
systemctl --user enable --now phase5-export-events.timer
