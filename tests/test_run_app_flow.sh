#!/bin/bash
# #3854: tools/run-app-flow. The browser cases run where a browser is
# found: PW_CDP_URL (CI, browser image), else CHROME, else the offline
# browser image via tools/check-comms-app-browser --run. None: SKIP.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RAF=${RAF:-$D/tools/run-app-flow}
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
t "no args -> usage, exit 2" '"$RAF" >/dev/null 2>&1; [ $? = 2 ]'
t "tap checks elementFromPoint" 'grep -q "document.elementFromPoint(x, y)" "$RAF"'
O=$(mktemp -d); trap 'rm -rf "$O"' EXIT
if [ -n "${PW_CDP_URL:-}${CHROME:-}" ]; then
  out=$(python3 -B "$D/tests/run_app_flow_cases.py" x "$O" 2>&1); rc=$?
elif [ -z "${RAF_NO_IMAGE:-}" ]; then
  mkdir "$O/keep"
  out=$("$D/tools/check-comms-app-browser" --run tests/run_app_flow_cases.py "$O/keep" 2>&1); rc=$?
else rc=3; out=; fi
echo "$out" | tail -12
if [ $rc = 3 ]; then echo "SKIP browser cases: no browser here"
else t "browser cases pass" '[ $rc = 0 ]'; fi
exit $fail
