#!/bin/bash
# install-phase5-units.sh: install the phase 5 env file (#2268). No root.
# The phase 5 ticks and the board follower are clock jobs now
# (modules/clock/user-jobs-fast.d/, #2641, #2650); no timer is enabled.
# Leaves runner.timer out until the run-as-worker card lands.
# Writes phase5-shadow.env from a template; an existing file is kept.
set -eu
here=$(dirname "$(readlink -f "$0")")
envf=$HOME/.config/claude-vps/phase5-shadow.env
state=$HOME/.local/state/claude-hub
mkdir -p "$(dirname "$envf")"
if [ -e "$envf" ]; then
  echo "kept existing $envf"
else
  sed -e "s#%HOME%#$HOME#g" -e "s#%STATE%#$state#g" \
    "$here"/phase5-shadow.env.template > "$envf"
  echo "wrote $envf"
fi
