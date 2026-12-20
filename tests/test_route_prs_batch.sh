#!/bin/bash
# #1530: route-prs --batch answers all "WORKER CARD" rows from one set
# of list reads; each row equals the single call; a tick of N review
# rows costs one route-prs process, not N.
# RP=path overrides route-prs (mutation checks).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RP=${RP:-$D/tools/route-prs}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0; fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1))
  else echo "FAIL $1"; fail=$((fail+1)); fi; }
printf "PUBLIC_REPO=o/p\n" >"$T/board.env"
ASK='<!-- manager: changes -->'
cat >"$T/gh" <<EOF2
#!/bin/bash
echo "\$*" >>"$T/gh.log"
case "\$1 \$2" in
  "pr list") echo '[{"number":5,"state":"OPEN","url":"u5","mergeable":"MERGEABLE","headRefName":"claude3/9-x","headRefOid":"abc123","mergedAt":null,"body":"","statusCheckRollup":[]},{"number":6,"state":"OPEN","url":"u6","mergeable":"CONFLICTING","headRefName":"claude4/8-y","headRefOid":"def456","mergedAt":null,"body":"","statusCheckRollup":[]},{"number":7,"state":"MERGED","url":"u7","headRefName":"claude3/4-z","headRefOid":"f","mergedAt":"2026-12-15T05:00:00Z","body":""}]' ;;
  "pr view") case "\$3" in
    5) echo '{"number":5,"mergeable":"MERGEABLE","statusCheckRollup":[]}' ;;
    6) echo '{"number":6,"mergeable":"CONFLICTING","statusCheckRollup":[]}' ;;
    *) exit 1 ;; esac ;;
  "api --paginate")
    case "\$3" in
      repos/o/p/commits/*) echo 2026-12-15T01:00:00Z ;;
      repos/o/p/issues/5/comments*) echo '{"login":"me","body":"$ASK","at":"2026-12-15T02:00:00Z"}' ;;
      repos/o/p/issues/*) : ;;
      repos/o/p/pulls/*) : ;;
      *) exit 1 ;;
    esac ;;
  *) exit 1 ;;
esac
EOF2
chmod +x "$T/gh"
env_() { GH=$T/gh ROUTE_OWNER=me BOARD_CONFIG=$T/board.env \
  ROUTE_PRS_CACHE_TTL=0 REVIEW_DIR=$T/rv "$@"; }
one() { env_ "$RP" "$1" "$2"; }
ROWS=$'claude3 9\nclaude4 8\nclaude3 4\nclaude5 1'
: >"$T/gh.log"
B=$(printf '%s\n' "$ROWS" | env_ "$RP" --batch)
LISTS=$(grep -c '^pr list' "$T/gh.log"); export LISTS
VIEWS=$(grep -c '^pr view' "$T/gh.log"); export VIEWS
t "B1 one JSON line per row" '[ "$(echo "$B" | wc -l)" = 4 ]'
same=1; export same
while read -r w c; do
  want=$(one "$w" "$c")
  got=$(echo "$B" | python3 -I -c 'import json,sys
w,c=sys.argv[1],int(sys.argv[2])
for l in sys.stdin:
    j=json.loads(l)
    if (j["worker"],j["card"])==(w,c): print(json.dumps(j["prs"]))' "$w" "$c")
  [ "$want" = "$got" ] || { same=0; export same; echo "  differs: $w $c"; }
done <<<"$ROWS"
t "B2 batch row == single call, every row" '[ $same = 1 ]'
t "B3 change request seen in batch" 'echo "$B" | grep -q "\"changes\": true"'
t "B4 conflict seen in batch" 'echo "$B" | grep -q "\"fix\": \"conflict\""'
t "B5 batch read each pr list once (2 lists, 1 view per open PR, #1554)" '[ "$LISTS" = 2 ] && [ "$VIEWS" = 2 ]'
t "B6 row with no PR gives empty list" 'echo "$B" | grep -q "\"card\": 1, \"prs\": \[\]"'
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
