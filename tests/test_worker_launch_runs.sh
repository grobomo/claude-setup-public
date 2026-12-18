#!/bin/sh
# Tests for runs.log in modules/remote-workers/worker-launch (#1399).
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
W=${LAUNCH_TOOL:-$D/modules/remote-workers/worker-launch}
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
export WORKER_LAUNCH_STATE=$T/.local/state/claude-setup
mkdir -p "$T/.local/state/claude-setup"
R=$T/.local/state/claude-setup/runs.log
now=$(date +%s)
{
echo "$((now-200000)) 1 start"
echo "$((now-200000)) 1 end 0"
echo "$((now-60)) 2 start"
echo "junk line"
echo "$((now-30)) 2 end 3"
} >"$R"
out=$(python3 -I "$W" runs)
echo "$out" | python3 -I -c '
import json, sys
j = json.load(sys.stdin)
r = j["runs"]
assert [x[1:] for x in r] == [[2, "start", None], [2, "end", 3]], r
' && ok "runs: last 24 h only, junk skipped" || no "runs ($out)"
# log_run called directly (start itself needs the real claude)
i=0; while [ $i -lt 2100 ]; do echo "$now 9 start"; i=$((i+1)); done >"$R"
python3 -I - "$W" <<'PY' && ok "log_run appends and caps" || no "log_run"
import importlib.machinery, importlib.util, sys
ld = importlib.machinery.SourceFileLoader("wl", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("wl", ld))
ld.exec_module(m)
m.log_run("55", "start")
m.log_run("55", "end", 4)
n = open(m.STATE + "/runs.log").read().splitlines()
assert len(n) == 2000 and n[-2].endswith(" 55 start ") and n[-1].endswith(" 55 end 4"), n[-3:]
PY
# start() really logs both events (start needs the real claude: check source)
grep -q 'log_run(card, "start")' "$W" && grep -q 'log_run(card, "end", rc)' "$W" \
  && ok "start() logs start and end" || no "start() calls"
exit $fail
