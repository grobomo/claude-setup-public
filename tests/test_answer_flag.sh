#!/bin/bash
# Tests for tools/answer-flag (#1532): a flagged card is handed
# back to the workers after the reply; a manager-own card and a
# FLAG USER card keep the manager label. Fake secretary and
# route-act record their calls; no network.
set -u
H=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
L=$T/log
printf '#!/bin/bash\necho "$*" >>%s\n' "$L" >"$T/sec"
printf '#!/bin/bash\necho "act $*" >>%s\n' "$L" >"$T/act"
chmod +x "$T/sec" "$T/act"
cat >"$T/flags" <<'J'
{"card": 1529, "kind": "flag", "text": "x"}
{"card": 77, "kind": "user", "text": "y"}
not json
J
export SECRETARY=$T/sec ROUTE_ACT_CMD=$T/act ROUTE_FLAGS=$T/flags
fail=0
check() { # NAME WANT
  got=$(cat "$L" 2>/dev/null); rm -f "$L"
  if [ "$got" = "$2" ]; then echo "ok: $1"
  else echo "FAIL: $1: got [$got] want [$2]"; fail=1; fi
}
"$H/tools/answer-flag" 1529 "fixed, go on" >/dev/null
check "flagged card -> reply then relabel" \
  "say #1529 fixed, go on
act relabel 1529"
"$H/tools/answer-flag" 1600 "noted" >/dev/null
check "manager-own card keeps manager" "say #1600 noted"
"$H/tools/answer-flag" 77 "asked" >/dev/null
check "FLAG USER card keeps manager" "say #77 asked"
printf '#!/bin/bash\nexit 1\n' >"$T/sec"
"$H/tools/answer-flag" 1529 "x" >/dev/null 2>&1
check "reply refused -> no relabel" ""
"$H/tools/answer-flag" abc x >/dev/null 2>&1
if [ $? -eq 2 ]; then echo "ok: bad card -> usage"
else echo "FAIL: bad card"; fail=1; fi
exit $fail
