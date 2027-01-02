#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC1091  # check strings run via eval
# #1701: the comms app lists manager-repo cards (MANAGER_REPO, via
# tools/board_repo.py) with full OWNER/REPO#N refs, shows them by full
# ref, and refuses a bare #N that is in both repos. Fake gh, no network.
D=$(cd "$(dirname "$0")" && pwd); S=$D/../serve-comms-app.py
T=$(mktemp -d); PID=""
trap 'kill $PID 2>/dev/null; rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cp "$D/fake-gh.py" "$T/gh"; chmod +x "$T/gh"; mkdir -p "$T/st"
printf '#1 [Next] old next\n#2 [Waiting on user] needs you\n' > "$T/st/board-snapshot.txt"
printf '#!/bin/sh\necho "#2 [Verify] x"\n' > "$T/board"; chmod +x "$T/board"
. "$D/lib/free_port.sh"; TP=$(free_port); U=http://127.0.0.1:$TP
export GH=$T/gh STATE_DIR=$T/st BOARD=$T/board POSTED=$T/posted COMMS_REPO=o/r REPO=o/r
export MANAGER_REPO=o/m BOARD_CONFIG=$T/none BIND=127.0.0.1 PORT=$TP OPEN_FULL_S=0
export COMMS_PEOPLE='127.0.0.1=user1' WG_PEOPLE_FILE=$T/x CLAUDE_STATUS_DIRS=$T/x SCOPE_CMD=''
python3 -I "$S" > "$T/log" 2>&1 & PID=$!
for _ in $(seq 30); do curl -s -o /dev/null "$U/" && break; sleep 0.3; done
for _ in $(seq 20); do out=$(curl -s "$U/api/list"); [ "$out" != "[]" ] && break; sleep 0.3; done
refs=$(echo "$out" | python3 -c 'import json,sys; print(" ".join(sorted(r.get("ref","") for r in json.load(sys.stdin))))')
check "M1 manager card listed with its full ref" '[[ " $refs " == *" o/m#50 "* ]]'
check "M2 worker cards carry a full ref too" '[[ " $refs " == *" o/r#2 "* && " $refs " == *" o/r#1 "* ]]'
out=$(curl -s "$U/api/issue/o/m/50")
check "M3 manager card shows by full ref" '[[ "$out" == *"\"ref\": \"o/m#50\""* && "$out" == *"manager body"* ]]'
out=$(curl -s -w ' %{http_code}' "$U/api/issue/1")
check "M4 bare #1 (in both repos) is refused" '[[ "$out" == *" 409" && "$out" == *"o/m#1"* ]]'
out=$(curl -s "$U/api/issue/50")
check "M5 bare #50 (manager only) resolves to the manager repo" '[[ "$out" == *"\"ref\": \"o/m#50\""* ]]'
# #4640: a worker holding worker-repo #50 must not show on manager card #50
SD=$T/st/status; mkdir -p "$SD"; now=$(date +%s)
printf '{"name":"cw","time":%s,"text":"editing"}' "$now" > "$SD/cw.json"
printf '{"time":%s,"task":"#50 writing"}' "$now" > "$SD/cw.task"
out=$(curl -s "$U/api/issue/50")
bk=$(echo "$out" | python3 -c 'import json,sys; print("block" in json.load(sys.stdin))')
rm -f "$SD/cw.json" "$SD/cw.task"
check "M8 manager card (bare #50) has no block key even when a worker holds #50 (#4640)" '[ "$bk" = False ]'
out=$(curl -s -w ' %{http_code}' "$U/api/issue/2")
check "M6 bare #2 (worker only) still works" '[[ "$out" == *"needs you"* && "$out" == *" 200" ]]'
out=$(curl -s -w ' %{http_code}' "$U/api/issue/x/y/1")
check "M7 a repo that is not a board repo is refused" '[[ "$out" == *" 404" ]]'
echo "passed $pass, failed $fail"; [ "$fail" = 0 ] || { tail -5 "$T/log"; exit 1; }
