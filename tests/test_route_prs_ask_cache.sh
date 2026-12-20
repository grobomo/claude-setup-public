#!/bin/bash
# #1610: route-prs caches the per-PR REST reads on (updatedAt, head).
# Fake gh counts "api --paginate" calls. RP=path overrides route-prs.
# shellcheck disable=SC2034  # O1/N1 are read inside eval strings
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RP=${RP:-$D/tools/route-prs}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0; fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1))
  else echo "FAIL $1"; fail=$((fail+1)); fi; }
printf "REPO=o/r\nPUBLIC_REPO=o/p\n" >"$T/board.env"
echo 2026-12-15T05:00:00Z >"$T/upd"; echo abc123 >"$T/head"
cat >"$T/gh" <<EOF2
#!/bin/bash
echo "\$*" >>"$T/gh.log"
case "\$1 \$2" in
  "pr list") echo '[{"number":5,"state":"OPEN","url":"u5","mergeable":"MERGEABLE","headRefName":"claude3/9-x","headRefOid":"'\$(cat "$T/head")'","mergedAt":null,"body":"","statusCheckRollup":[],"updatedAt":"'\$(cat "$T/upd")'"}]' ;;
  "pr view") echo '{"number":5,"mergeable":"MERGEABLE","statusCheckRollup":[]}' ;;
  "api --paginate")
    case "\$3" in
      repos/o/p/pulls/5/commits*) echo '{"d":"2026-12-15T01:00:00Z","m":false}' ;;
      repos/o/p/issues/5/comments*) cat "$T/c.jsonl" ;;
      repos/o/p/pulls/5/reviews*) : ;;
      *) exit 1 ;;
    esac ;;
  *) exit 1 ;;
esac
EOF2
chmod +x "$T/gh"
ASK='<!-- manager: changes -->'
printf '{"login":"me","body":"%s","at":"2026-12-15T02:00:00Z"}\n' "$ASK" >"$T/c.jsonl"
run() { : >"$T/gh.log"
  OUT=$(GH=$T/gh ROUTE_OWNER=me BOARD_CONFIG=$T/board.env STATE_DIR=$T/st \
    ROUTE_PRS_CACHE_TTL=0 REVIEW_DIR=$T/rv "$RP" claude3 9)
  N=$(grep -c "^api " "$T/gh.log"); }
run; O1=$OUT; N1=$N
t "C1 first run reads REST (comments, reviews, commits)" '[ "$N1" = 3 ]'
run
t "C2 second run, nothing changed -> 0 REST calls" '[ "$N" = 0 ]'
t "C3 output byte-identical from the cache" '[ "$OUT" = "$O1" ]'
echo 2026-12-15T06:00:00Z >"$T/upd"; run
t "C4 updatedAt changed -> that PR read again" '[ "$N" = 3 ]'
run
t "C5 and cached again" '[ "$N" = 0 ]'
: >"$T/c.jsonl"
ROUTE_PRS_ASK_TTL=0 run
t "C6 TTL 0 -> always read" '[ "$N" = 2 ]'
rm -rf "$T/st"; echo "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >"$T/upd"; run; run
t "C7 updatedAt under 5 s old -> never cached" '[ "$N" = 2 ]'
echo 2026-12-15T07:00:00Z >"$T/upd"; mkdir -p "$T/st"; echo '[' >"$T/st/route-prs-ask.json"; run
t "C8 corrupt cache file -> reads, no crash" '[ "$N" = 2 ] && [ -n "$OUT" ]'
echo 2026-12-15T08:00:00Z >"$T/upd"; run; echo def456 >"$T/head"; run
t "C9 same updatedAt, new head -> read again" '[ "$N" = 2 ]'
# C10/C11: default TTL is 5 min: an entry 299 s old is reused, 301 s old is read again
echo 2026-12-15T09:00:00Z >"$T/upd"; run
age() { python3 -I -c 'import json,sys,time
f=sys.argv[1]; d=json.load(open(f))
for v in d.values(): v["at"]=time.time()-float(sys.argv[2])
json.dump(d,open(f,"w"))' "$T/st/route-prs-ask.json" "$1"; }
age 299; run
t "C10 entry 299 s old (default TTL) -> still cached" '[ "$N" = 0 ]'
age 301; run
t "C11 entry 301 s old -> expired, read again" '[ "$N" = 2 ]'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
