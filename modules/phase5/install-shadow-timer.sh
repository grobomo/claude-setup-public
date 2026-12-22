#!/bin/bash
# install-shadow-timer.sh: install the replies shadow tick as a user timer (#2150). No root.
set -e
here=$(dirname "$(readlink -f "$0")")
d=$HOME/.config/systemd/user
mkdir -p "$d"
cp "$here"/units/phase5-shadow-tick.* "$d"/
systemctl --user daemon-reload
systemctl --user enable --now phase5-shadow-tick.timer
