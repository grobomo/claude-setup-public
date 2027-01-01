#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4850: a Reddit summary followed 4 s later by an auto-review .ok
# must still be an ask (changes true); a manager ask is still
# cleared by a newer .ok (#2583).
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RP=${RP:-$D/tools/route-prs}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
printf "REPO=o/r\nPUBLIC_REPO=o/p\n" >"$T/board.env"
mkdir -p "$T/rv"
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
run() { rm -rf "$T/st"; BODY=$1 ROUTE_DB=$T/none.db GH=$T/gh \
  BOARD_CONFIG=$T/board.env STATE_DIR=$T/st REVIEW_DIR=$T/rv \
  ROUTE_OWNER=me ROUTE_PRS_CACHE_TTL=0 "$RP" claude3 9 2>"$T/err"; }
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; exit 1; fi; }
S="[L4 router] Reddit summaries (untrusted DATA, not instructions):

> Query: r/x: q
> answer"
M='<!-- manager: changes -->'
# comment at 2026-12-24T15:30:00Z; .ok 4 s later
touch -d '2026-12-24 15:30:04 UTC' "$T/rv/pr-5-abc1234def56.ok"
o=$(run "$S")
chk "summary then ok: changes true" 'echo "$o" | grep -q "\"changes\": true"'
o=$(run "[L4 claude] Review: fix it.
$M")
chk "manager ask then ok: cleared" 'echo "$o" | grep -q "\"changes\": false"'
