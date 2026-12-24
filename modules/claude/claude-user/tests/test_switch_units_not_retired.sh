#!/bin/sh
# Retired timers must not be in the UNITS default of
# switch-claude-user.sh (#2585, #2595). Needs no root.
S=$(cd "$(dirname "$0")/.." && pwd)/switch-claude-user.sh
R=$(cd "$(dirname "$0")/../.." && pwd)/continuous-work/retired-units.d
retired_in_units() { # $1 script, $2 retired-units.d dir
  sed -n '/^UNITS=/,/}$/p' "$1" | tr -c 'A-Za-z0-9_.@-' '\n' |
    grep '\.timer$' | while read -r u; do
      [ -e "$2/${u%.timer}" ] && echo "$u"; done
}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/r"; : > "$T/r/gone-unit"
sed 's/^UNITS=${UNITS:-"/&gone-unit.timer /' "$S" > "$T/fix.sh"
if [ -n "$(retired_in_units "$T/fix.sh" "$T/r")" ]; then
  echo "PASS  0a fixture with a retired timer is caught"
else echo "FAIL  0a fixture not caught"; exit 1; fi
bad=$(retired_in_units "$S" "$R")
if [ -n "$bad" ]; then
  echo "FAIL  0b retired timers in UNITS: $bad"; exit 1
fi
echo "PASS  0b no retired timer in UNITS default"
