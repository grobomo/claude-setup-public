#!/bin/bash
# #1390: CANCELLED checks are rerun once per head, never a fix run.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RP=${RP:-$D/tools/route-prs}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
printf "REPO=o/r\nPUBLIC_REPO=o/p\n" >"$T/board.env"
cat >"$T/gh" <<'EOF2'
#!/bin/bash
case $1 in
  run) echo "$3" >>"$T_LOG"; exit 0 ;;
  pr) ;; *) exit 0 ;;
esac
st=; for a in "$@"; do [ "$p" = --state ] && st=$a; p=$a; done
view=0; [ "$2" = view ] && view=1
python3 -I - "$CONC" "$view" <<'PY'
import json, sys
c = sys.argv[1]
view = sys.argv[2] == "1"
chk = [{"__typename": "CheckRun", "name": "t", "status": "COMPLETED",
        "conclusion": c, "detailsUrl": "https://x/actions/runs/777/job/1"}]
row = ({"number": 5, "state": "OPEN", "url": "u",
  "mergeable": "MERGEABLE", "headRefName": "claude3/9-x",
  "headRefOid": "abcdef1234567890", "mergedAt": None, "body": "",
  "statusCheckRollup": chk})
print(json.dumps(row if view else [row]))
PY
EOF2
chmod +x "$T/gh"
run() { CONC=$1 T_LOG=$T/log GH=$T/gh BOARD_CONFIG=$T/board.env \
  STATE_DIR=$T/st ROUTE_OWNER=me ROUTE_PRS_CACHE_TTL=0 "$RP" claude3 9; }
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; exit 1; fi; }
o=$(run CANCELLED)
chk "cancelled: no fix" 'echo "$o" | grep -q "\"fix\": \"\""'
chk "cancelled: pending" 'echo "$o" | grep -q "\"pending\": true"'
chk "cancelled: one rerun" '[ "$(cat $T/log)" = 777 ]'
o=$(run CANCELLED)
chk "same head again: no second rerun" '[ "$(wc -l <$T/log)" = 1 ]'
chk "cancelled twice: fix set" \
  'echo "$o" | grep -q "\"fix\": \"ci: cancelled twice: t\""'
chk "cancelled twice: not pending" \
  'echo "$o" | grep -q "\"pending\": false"'
rm -rf "$T/st" "$T/log"
o=$(run FAILURE)
chk "failure: fix run" 'echo "$o" | grep -q "\"fix\": \"ci: t\""'
chk "failure: no rerun" '[ ! -e $T/log ]'
run SUCCESS >/dev/null
chk "green: no rerun" '[ ! -e $T/log ]'
