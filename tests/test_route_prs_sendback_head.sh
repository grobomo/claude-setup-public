#!/bin/bash
# #3862: a "Merge sweep: CI red at commit SHA7" send-back that names
# an older commit than the PR head is stale: changes false, one
# stderr line. Same SHA7 as the head, or no commit named: as before.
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
  api) case "$3" in
    */issues/5/comments*) python3 -I -c 'import json,sys
print(json.dumps({"login":"me","body":sys.argv[1],
 "at":"2026-12-24T15:30:00Z","sha":""}))' "$BODY" ;;
    */pulls/5/commits*) echo '{"d":"2026-12-24T15:20:00Z","m":false}' ;;
  esac; exit 0 ;;
  pr) ;; *) exit 0 ;;
esac
row='{"number":5,"state":"OPEN","url":"u/5","mergeable":"MERGEABLE","headRefName":"claude3/9-x","headRefOid":"abc1234def567","mergedAt":null,"body":"","statusCheckRollup":[]}'
if [ "$2" = view ]; then echo "$row"; else echo "[$row]"; fi
EOF2
chmod +x "$T/gh"
M='<!-- manager: changes -->'
run() { rm -rf "$T/st"; BODY=$1 ROUTE_DB=$T/none.db GH=$T/gh \
  BOARD_CONFIG=$T/board.env STATE_DIR=$T/st ROUTE_OWNER=me \
  ROUTE_PRS_CACHE_TTL=0 "$RP" claude3 9 2>"$T/err"; }
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; exit 1; fi; }
red="[L4 router] Merge sweep: CI red at commit"
o=$(run "$red 9999999: test. Sent back.
$M")
chk "older commit named: changes false" 'echo "$o" | grep -q "\"changes\": false"'
chk "one stderr line names both" '[ "$(grep -c "9999999.*abc1234" "$T/err")" = 1 ]'
o=$(run "$red abc1234: test. Sent back.
$M")
chk "head commit named: changes true" 'echo "$o" | grep -q "\"changes\": true"'
chk "head named: no stale line" '! grep -q stale "$T/err"'
o=$(run "[L4 claude] Review: fix it.
$M")
chk "no commit named: old rule, changes" 'echo "$o" | grep -q "\"changes\": true"'
