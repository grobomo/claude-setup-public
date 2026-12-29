#!/bin/bash
# #3931: fix() judges each check name by its newest run only.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RP=${RP:-$D/tools/route-prs}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
printf "REPO=o/r\nPUBLIC_REPO=o/p\n" >"$T/board.env"
cat >"$T/gh" <<'EOF2'
#!/bin/bash
[ "$1" = pr ] || exit 0
view=0; [ "$2" = view ] && view=1
python3 -I - "$CHK" "$view" <<'PY'
import json, sys
chk = json.loads(sys.argv[1])
row = {"number": 5, "state": "OPEN", "url": "u",
  "mergeable": "MERGEABLE", "headRefName": "claude3/9-x",
  "headRefOid": "abcdef1234567890", "mergedAt": None, "body": "",
  "statusCheckRollup": chk}
print(json.dumps(row if sys.argv[2] == "1" else [row]))
PY
EOF2
chmod +x "$T/gh"
run() { CHK=$1 GH=$T/gh BOARD_CONFIG=$T/board.env STATE_DIR=$T/st \
  ROUTE_OWNER=me ROUTE_PRS_CACHE_TTL=0 "$RP" claude3 9; }
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; exit 1; fi; }
cr() { echo "{\"__typename\":\"CheckRun\",\"name\":\"lint\",\"status\":\"$1\",\"conclusion\":\"$2\",\"startedAt\":\"$3\"}"; }
o=$(run "[$(cr COMPLETED FAILURE 2026-01-01T00:00:00Z),$(cr COMPLETED SUCCESS 2026-01-01T01:00:00Z)]")
chk "old FAILURE, new SUCCESS: no fix" 'echo "$o" | grep -q "\"fix\": \"\""'
o=$(run "[$(cr COMPLETED FAILURE 2026-01-01T01:00:00Z),$(cr COMPLETED SUCCESS 2026-01-01T00:00:00Z)]")
chk "old SUCCESS, new FAILURE: ci: lint" 'echo "$o" | grep -q "\"fix\": \"ci: lint\""'
o=$(run "[$(cr COMPLETED FAILURE 2026-01-01T00:00:00Z),$(cr IN_PROGRESS NONE 2026-01-01T01:00:00Z)]")
chk "newest not finished: pending" 'echo "$o" | grep -q "\"pending\": true"'
chk "newest not finished: no fix" 'echo "$o" | grep -q "\"fix\": \"\""'
o=$(run '[{"__typename":"StatusContext","context":"ci/x","state":"FAILURE"}]')
chk "failed status context: red" 'echo "$o" | grep -q "\"fix\": \"ci: ci/x\""'
