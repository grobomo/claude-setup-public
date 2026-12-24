#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# wiki/queue/2553.steps (#2553): the pin matches HEAD, check-steps-pins
# passes, the plan runs install-hub.sh, and the pinned installer has
# the user-manager restart.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S=${STEPS:-$D/wiki/queue/2553.steps}
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
read -r _ src dst sum < <(grep '^gsu-file ' "$S")
ok "one pin" '[ "$(grep -c "^gsu-file " "$S")" = 1 ]'
ok "pin is install-hub.sh under /opt" '[ "$src" = modules/hub/install-hub.sh ] && [ "$dst" = "/opt/claude-setup/$src" ]'
ok "sha256 matches HEAD" '[ "$(sha256sum < "$D/$src" | cut -d" " -f1)" = "$sum" ]'
ok "check-steps-pins passes" 'python3 "$D/tools/check-steps-pins" "$S" >/dev/null'
ok "runs the installer for one account" 'grep -qx "/opt/claude-setup/modules/hub/install-hub.sh [a-z0-9_-]*" "$S"'
ok "installer has the restart" 'grep -q "restart \"user@\$uid.service\"" "$D/$src"'
ok "header warns about the restart" 'grep -q "claude-wake.timer starts it again" "$S"'
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
