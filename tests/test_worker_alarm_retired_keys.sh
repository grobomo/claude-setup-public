#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4741: RETIRED-KEY keeps a retired key until a card or commit names it,
# however old its row is (no 48 h window).
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf '{"key": "dl-00000009", "kind": "retired", "claims": 2, "priority": "", "t": 1}\n' > "$T/p0-step-claims.jsonl.retired"
echo '{"dl-00000009": 2}' > "$T/p0-step-claims.jsonl.counts"
: > "$T/titles"; : > "$T/log"
run() {
  PLANNER_STATE_DIR="$T" ALARM_RETIRED_TITLES_CMD="cat $T/titles" ALARM_RETIRED_MAINLOG_CMD="cat $T/log" \
  python3 -I - "$D" <<'PY'
import importlib.machinery, importlib.util, sys, time
ldr = importlib.machinery.SourceFileLoader("wa", sys.argv[1] + "/tools/worker-alarm")
sp = importlib.util.spec_from_loader("wa", ldr); wa = importlib.util.module_from_spec(sp); ldr.exec_module(wa)
print(wa.retired_keys(time.time() + 9 * 86400).get("flow:retiredkey", (0, ""))[1])
PY
}
out=$(run)
case "$out" in *"RETIRED-KEY: 1 "*dl-00000009*) echo "PASS old row still alarms";; *) echo "FAIL old row dropped: $out"; exit 1;; esac
echo "#5 Build dl-00000009" > "$T/titles"
out=$(run)
[ -z "$out" ] && echo "PASS a card names it, alarm clears" || { echo "FAIL still alarms: $out"; exit 1; }
# a twin row in CLAIMS.carded ("twin of KEY", #4741) names the key too
: > "$T/titles"
out=$(run)
case "$out" in *dl-00000009*) ;; *) echo "FAIL setup: no alarm before twin row: $out"; exit 1;; esac
echo '{"dl-00000009": "twin of dl-00000001"}' > "$T/p0-step-claims.jsonl.carded"
out=$(run)
[ -z "$out" ] && echo "PASS a carded twin row clears the alarm" || { echo "FAIL twin still alarms: $out"; exit 1; }
