#!/usr/bin/env bash
# Tests #1167: route-prs asks gh for the login once an hour (not once per
# process), and board sync-now skips its GraphQL read when another sync-now
# ran under 60 s ago with the same task lines and no board write since.
# Usage: bash tests/test_gh_call_cache.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }

# --- route-prs: 3 PRs, 1 user call
printf "REPO=o/r\nPUBLIC_REPO=o/p\n" >"$T/board.env"
cat >"$T/gh1" <<'STUB'
#!/bin/bash
T=$(dirname "$0")
if [ "$1" = api ] && [ "$2" = user ]; then echo user >>"$T/ulog"; echo me; exit 0; fi
# #1374: route-prs reads comments, reviews, commits over REST.
# #1541: it asks for the login only when a comment has the marker
[ "$1" = api ] && [ "$2" = --paginate ] && {
  case $3 in */comments*)
    echo '{"login":"me","body":"<!-- manager: changes -->","at":"2026-01-01T01:00:00Z"}' ;;
  */commits*) echo '{"d":"2026-01-01T00:00:00Z","m":false}' ;;
  esac; exit 0; }
[ "$1 $2" = "pr view" ] && { echo "{\"number\": $3, \"mergeable\": \"MERGEABLE\", \"statusCheckRollup\": []}"; exit 0; }
[ "$1" = pr ] && python3 -I - <<'PY'
import json
print(json.dumps([{"number": n, "state": "OPEN", "url": "u", "mergeable": "MERGEABLE",
  "headRefName": "claude3/%d-x" % n, "headRefOid": "a", "mergedAt": None, "body": "",
  "statusCheckRollup": []} for n in (801, 802, 803)]))
PY
exit 0
STUB
chmod +x "$T/gh1"
for c in 801 802 803; do
  GH=$T/gh1 BOARD_CONFIG=$T/board.env STATE_DIR=$T/sd ROUTE_PRS_CACHE_TTL=0 \
    "$ROOT/tools/route-prs" claude3 "$c" >/dev/null 2>&1
done
out=$(wc -l <"$T/ulog" 2>/dev/null)
check "R1 three route-prs runs (3 PRs): one api user call" '[ "$(cat "$T/ulog" 2>/dev/null | wc -l)" = 1 ]'
touch -d '2 hours ago' "$T/sd/route-prs-owner"
GH=$T/gh1 BOARD_CONFIG=$T/board.env STATE_DIR=$T/sd ROUTE_PRS_CACHE_TTL=0 "$ROOT/tools/route-prs" claude3 801 >/dev/null 2>&1
check "R2 login file older than 1 h: asked again" '[ "$(wc -l <"$T/ulog")" = 2 ]'

# --- board sync-now
export GH_LIMIT_DIR=$T/state GH=$T/gh BOARD_CONFIG=$T/board.env BOARD_SEEN=$T/seen.json
export BOARD_SNAPSHOT=$T/snap SECRETARY_DB=$T/none.db BOARD_P0_FILE=$T/p0
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' >"$T/board.env"
cat >"$T/gh" <<'STUB'
#!/bin/bash
T=$(dirname "$0")
echo "$*" | grep -q 'items(' && echo graphql >>"$T/glog"
if echo "$*" | grep -q 'items('; then
  echo '{"data":{"viewer":{"projectV2":{"items":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"id":"I1","updatedAt":"a","fieldValueByName":{"name":"Now"},"agent":null,"content":{"number":1,"state":"OPEN","updatedAt":"a","title":"one","labels":{"nodes":[]},"issueFieldValues":{"nodes":[]}}}]}}}}}'
elif echo "$*" | grep -q 'Status'; then
  echo '{"data":{"viewer":{"projectV2":{"id":"P","field":{"id":"F","options":[{"id":"o1","name":"Now"},{"id":"o2","name":"Queued"},{"id":"o3","name":"Done"}]}}}}}'
fi
exit 0
STUB
chmod +x "$T/gh"
printf '#!/bin/bash\ncat "%s/now"\n' "$T" >"$T/nowcmd"; chmod +x "$T/nowcmd"
export BOARD_NOW=$T/nowcmd
B="python3 -I $ROOT/tools/board"
reads() { [ -f "$T/glog" ] && wc -l <"$T/glog" || echo 0; }
echo "1 w1" >"$T/now"
$B sync-now >/dev/null 2>&1; a=$(reads)
touch -d '10 minutes ago' "$T/state/cards-v2.json"   # copy older than its 30 s TTL
$B sync-now >/dev/null 2>&1; b=$(reads)
out="after first $a, after second $b"
check "S1 first sync-now reads; second (same lines, <60 s) reads nothing" '[ "$a" -ge 1 ] && [ "$b" = "$a" ]'
echo "2 w1" >"$T/now"
$B sync-now >/dev/null 2>&1; c=$(reads)
out="before $b, after change $c"
check "S2 a task line change forces a read" '[ "$c" -gt "$b" ]'
$B sync-now >/dev/null 2>&1; d=$(reads)
touch -d '10 minutes ago' "$T/state/cards-v2.json"
touch -d '2 minutes ago' "$T/state/sync-now.stamp"
$B sync-now >/dev/null 2>&1; e=$(reads)
out="same lines, stamp 2 min old: $d -> $e"
check "S3 stamp older than 60 s: reads again" '[ "$e" -gt "$d" ]'
touch -d '10 minutes ago' "$T/state/cards-v2.json"
$B sync-now >/dev/null 2>&1; f=$(reads)
python3 -I -c "import os,sys; os.utime(sys.argv[1], (0, 0))" "$T/state/cards-v2.json"  # a board write
$B sync-now >/dev/null 2>&1; g=$(reads)
out="after write: $f -> $g"
check "S4 a board write (copy dropped) forces a read" '[ "$g" -gt "$f" ]'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
