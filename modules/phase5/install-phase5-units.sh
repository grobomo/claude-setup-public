#!/bin/bash
# install-phase5-units.sh: install the phase 5 user units (#2268). No root.
# Installs builds, planner, review ticks and the board follower timer.
# Leaves runner.timer out until the run-as-worker card lands.
# Writes phase5-shadow.env from a template; an existing file is kept.
# Env: SKIP_SYSTEMCTL=1 (tests) only copies files.
set -eu
here=$(dirname "$(readlink -f "$0")")
root=$(dirname "$(dirname "$here")")
d=$HOME/.config/systemd/user
envf=$HOME/.config/claude-vps/phase5-shadow.env
state=$HOME/.local/state/claude-hub
mkdir -p "$d" "$(dirname "$envf")"
for n in builds planner review; do
  cp "$here"/units/phase5-$n-tick.service "$here"/units/phase5-$n-tick.timer "$d"/
done
cp "$root"/modules/ingest/follow.service.draft "$d"/board-follow.service
cp "$root"/modules/ingest/follow.timer.draft "$d"/board-follow.timer
if [ -e "$envf" ]; then
  echo "kept existing $envf"
else
  sed -e "s#%HOME%#$HOME#g" -e "s#%STATE%#$state#g" \
    "$here"/phase5-shadow.env.template > "$envf"
  echo "wrote $envf"
fi
units="phase5-builds-tick phase5-planner-tick phase5-review-tick board-follow"
if [ "${SKIP_SYSTEMCTL:-}" != 1 ]; then
  systemctl --user daemon-reload
  for u in $units; do systemctl --user enable --now "$u.timer"; done
fi
for u in $units; do echo "installed $u"; done
