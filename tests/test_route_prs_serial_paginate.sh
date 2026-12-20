#!/bin/bash
# #1634: route-prs runs one "api --paginate" at a time (GitHub's
# secondary limit counts in-flight requests), and uses 3 threads.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RP=${RP:-$D/tools/route-prs}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0; fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1))
  else echo "FAIL $1"; fail=$((fail+1)); fi; }
printf "REPO=o/r\nPUBLIC_REPO=o/p\n" >"$T/board.env"
cat >"$T/gh" <<EOF2
#!/bin/bash
case "\$1 \$2" in
  "pr list") python3 -I -c '
import json
print(json.dumps([{"number":n,"state":"OPEN","url":"u","mergeable":"MERGEABLE","headRefName":"claude3/9-x","headRefOid":"a","mergedAt":None,"body":"","statusCheckRollup":[],"updatedAt":""} for n in range(1,7)]))' ;;
  "pr view") echo "{\"number\":\$3,\"mergeable\":\"MERGEABLE\",\"statusCheckRollup\":[]}" ;;
  "api --paginate")
    mkdir "$T/busy" 2>/dev/null || echo overlap >>"$T/ov"
    sleep 0.05
    rmdir "$T/busy" 2>/dev/null ;;
  *) exit 1 ;;
esac
EOF2
chmod +x "$T/gh"
cp /dev/null "$T/out"
GH=$T/gh ROUTE_OWNER=me BOARD_CONFIG=$T/board.env STATE_DIR=$T/st \
  ROUTE_PRS_CACHE_TTL=0 REVIEW_DIR=$T/rv "$RP" claude3 9 >"$T/out" 2>&1
t "S1 router ran" 'grep -q "^\[" "$T/out"'
t "S2 no two paginate calls overlapped" '[ ! -e "$T/ov" ]'
grep -q 'ROUTE_PRS_THREADS") or 3' "$RP"
t "S3 default is 3 threads" '[ $? = 0 ]'
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
