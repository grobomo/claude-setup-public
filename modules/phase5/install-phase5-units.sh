#!/bin/bash
# install-phase5-units.sh: install the phase 5 env file (#2268). No root.
# The phase 5 ticks and the board follower are clock jobs now
# (modules/clock/user-jobs-fast.d/, #2641, #2650); no timer is enabled.
# Leaves runner.timer out until the run-as-worker card lands.
# Writes phase5-shadow.env from a template. An existing file is kept;
# only template keys it lacks are appended (#3088), never changed.
set -eu
here=$(dirname "$(readlink -f "$0")")
envf=$HOME/.config/claude-vps/phase5-shadow.env
state=$HOME/.local/state/claude-hub
mkdir -p "$(dirname "$envf")"
render() {
  sed -e "s#%HOME%#$HOME#g" -e "s#%STATE%#$state#g" \
    "$here"/phase5-shadow.env.template
}
if [ -e "$envf" ]; then
  echo "kept existing $envf"
  # A key line is KEY=... or "# KEY=..." (an optional key).
  render | while IFS= read -r line; do
    k=$(printf '%s\n' "$line" |
      sed -nE 's/^(# )?([A-Z][A-Z0-9_]*)=.*/\2/p')
    [ -n "$k" ] || continue
    grep -qE "^(# )?$k=" "$envf" && continue
    printf '%s\n' "$line" >> "$envf"
    echo "added $k to $envf"
  done
else
  render > "$envf"
  echo "wrote $envf"
fi
