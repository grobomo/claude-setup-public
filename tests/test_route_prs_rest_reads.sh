#!/bin/bash
# #1374: route-prs reads a PR's comments, reviews and head
# commit over REST (gh api), never `gh pr view` (GraphQL).
# RP=path overrides route-prs (mutation checks).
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
echo "\$*" >>"$T/gh.log"
case "\$1 \$2" in
  "pr list") echo '[{"number":5,"state":"OPEN","url":"u5","mergeable":"MERGEABLE","headRefName":"claude3/9-x","headRefOid":"abc123","mergedAt":null,"body":"","statusCheckRollup":[]}]' ;;
  "api --paginate")
    case "\$3" in
      repos/o/p/commits/abc123) echo 2026-12-15T01:00:00Z ;;
      repos/o/p/issues/5/comments*) cat "$T/c.jsonl" ;;
      repos/o/p/pulls/5/reviews*) cat "$T/r.jsonl" ;;
      *) exit 1 ;;
    esac ;;
  *) exit 1 ;;
esac
EOF2
chmod +x "$T/gh"
run() { : >"$T/gh.log"
  OUT=$(GH=$T/gh ROUTE_OWNER=me BOARD_CONFIG=$T/board.env \
    ROUTE_PRS_CACHE_TTL=0 REVIEW_DIR=$T/rv "$RP" claude3 9); }
fld() { python3 -I -c 'import json,sys
print(json.loads(sys.argv[1])[0][sys.argv[2]])' "$OUT" "$1"; }
cm() { # LOGIN TIME BODY -> one --jq output line
  printf '{"login":"%s","body":"%s","at":"%s"}\n' "$1" "$3" "$2"; }
ASK='<!-- manager: changes -->'
cm me 2026-12-15T02:00:00Z "$ASK" >"$T/c.jsonl"; : >"$T/r.jsonl"
run
t "R1 newer change comment -> changes" '[ "$(fld changes)" = True ]'
t "R2 ask text and time" \
  '[ "$(fld ask)" = "$ASK" ] && [ "$(fld ask_at)" = 1797300000 ]'
t "R3 no pr view; per-PR reads are api only" \
  '! grep -q "pr view" "$T/gh.log" && [ "$(grep -vc "^pr list" "$T/gh.log")" = 3 ] && ! grep -v "^pr list" "$T/gh.log" | grep -qv "^api "'
cm me 2026-12-15T00:30:00Z "$ASK" >"$T/c.jsonl"; run
t "R4 ask older than head -> no changes" '[ "$(fld changes)" = False ]'
cm other 2026-12-15T02:00:00Z "$ASK" >"$T/c.jsonl"; run
t "R5 other login -> no changes" '[ "$(fld changes)" = False ]'
: >"$T/c.jsonl"
cm me 2026-12-15T02:00:00Z "[claude] Review: changes x" >"$T/r.jsonl"; run
t "R6 review body counts too" '[ "$(fld changes)" = True ]'
cm me 2026-12-15T03:00:00Z "Fixed: done $ASK" >"$T/c.jsonl"; run
t "R7 newest Fixed reply ignored, review still asks" \
  '[ "$(fld ask)" = "[claude] Review: changes x" ]'
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
