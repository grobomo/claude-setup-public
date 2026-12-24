#!/bin/bash
# install-phase5-units.sh: install the board follower timer and the
# phase 5 env file (#2268). No root. The phase 5 ticks are clock
# jobs now (modules/clock/user-jobs-fast.d/phase5-*, #2641).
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
cp "$root"/modules/ingest/follow.service.draft "$d"/board-follow.service
cp "$root"/modules/ingest/follow.timer.draft "$d"/board-follow.timer
if [ -e "$envf" ]; then
  echo "kept existing $envf"
else
  sed -e "s#%HOME%#$HOME#g" -e "s#%STATE%#$state#g" \
    "$here"/phase5-shadow.env.template > "$envf"
  echo "wrote $envf"
fi
units="board-follow"
if [ "${SKIP_SYSTEMCTL:-}" != 1 ]; then
  systemctl --user daemon-reload
  for u in $units; do systemctl --user enable --now "$u.timer"; done
fi
for u in $units; do echo "installed $u"; done
