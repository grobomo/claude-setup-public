#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test (#4812): the app map is fresh, a new route joins it, and two
# short runs cover different areas (the second resumes at the cursor).
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "committed map is fresh" "python3 -I '$D/tools/build-app-map.py' --check"
chk "map has chat flow and /agents page" \
  "grep -q receptionist-chat '$D/modules/comms-app/app-map.json' && grep -q '\"/agents\"' '$D/modules/comms-app/app-map.json'"
# new route joins the map
cat >"$T/t.py" <<PY
import importlib.util, sys
s = importlib.util.spec_from_file_location("m", "$D/tools/build-app-map.py")
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
src = 'def do_GET(self):\n  if p == "/newthing":\n    pass\ndef do_POST(self):\n  if p == "/nope":\n    pass\n'
ids = [a["id"] for a in m.build(src, [{"id": "flow-x", "path": "/"}])]
sys.exit(0 if ids == ["/newthing", "flow-x"] else 1)
PY
chk "new route and extra area join; POST routes do not" "python3 -I '$T/t.py'"
# #4830: a startswith route joins the map as a wiki area
cat >"$T/s.py" <<PY
import importlib.util, sys
s = importlib.util.spec_from_file_location("m", "$D/tools/build-app-map.py")
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
src = 'def do_GET(self):\n  if p.startswith("/wiki/"):\n    pass\ndef do_POST(self):\n  pass\n'
a = m.build(src, [])
sys.exit(0 if len(a) == 1 and a[0]["kind"] == "wiki" and a[0]["id"] == "/wiki/" else 1)
PY
chk "startswith route joins the map as kind wiki" "python3 -I '$T/s.py'"
chk "committed map has a wiki area" "grep -q '\"kind\": \"wiki\"' '$D/modules/comms-app/app-map.json'"
printf '{"areas":[{"id":"a"},{"id":"b"},{"id":"c"}]}' >"$T/map.json"
N="$D/tools/app-watchdog-next"
r1=$(python3 -I "$N" "$T/map.json" "$T/cur" 2 | tr -d '\n')
r2=$(python3 -I "$N" "$T/map.json" "$T/cur" 2 | tr -d '\n')
chk "run 1 covers a,b" "[ '$r1' = '{\"id\": \"a\"}{\"id\": \"b\"}' ]"
chk "run 2 resumes at c then wraps to a" "[ '$r2' = '{\"id\": \"c\"}{\"id\": \"a\"}' ]"
chk "bad N refused" "! python3 -I '$N' '$T/map.json' '$T/cur' 0 >/dev/null"
echo "$P passed, $F failed"; [ "$F" = 0 ]
