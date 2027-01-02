#!/bin/bash
# #1374: route-prs reads a PR's comments, reviews and head
# commits over REST (gh api), never `gh pr view` (GraphQL).
# #1541: merge commits (2 parents) do not move the reference time.
# #1626: a later plain manager comment never hides a send-back.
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
  "pr view") echo '{"number":5,"mergeable":"MERGEABLE","statusCheckRollup":[]}' ;;
  "api --paginate")
    case "\$3" in
      repos/o/p/pulls/5/commits*) cat "$T/k.jsonl" ;;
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
co() { # TIME MERGE(true/false) -> one --jq output line
  printf '{"d":"%s","m":%s}\n' "$1" "$2"; }
co 2026-12-15T01:00:00Z false >"$T/k.jsonl"
cm me 2026-12-15T02:00:00Z "$ASK" >"$T/c.jsonl"; : >"$T/r.jsonl"
run
t "R1 newer change comment -> changes" '[ "$(fld changes)" = True ]'
t "R2 ask text and time" \
  '[ "$(fld ask)" = "$ASK" ] && [ "$(fld ask_at)" = 1797300000 ]'
t "R3 one pr view per PR (#1554); other per-PR reads are api only" \
  '[ "$(grep -c "^pr view" "$T/gh.log")" = 1 ] && [ "$(grep -c "^pr list" "$T/gh.log")" = 2 ] && [ "$(grep -vc "^pr " "$T/gh.log")" = 3 ] && ! grep -v "^pr " "$T/gh.log" | grep -qv "^api "'
cm me 2026-12-15T00:30:00Z "$ASK" >"$T/c.jsonl"; run
t "R4 ask older than head -> no changes" '[ "$(fld changes)" = False ]'
cm other 2026-12-15T02:00:00Z "$ASK" >"$T/c.jsonl"; run
t "R5 other login -> no changes" '[ "$(fld changes)" = False ]'
: >"$T/c.jsonl"
cm me 2026-12-15T02:00:00Z "[claude] Review: changes x" >"$T/r.jsonl"; run
t "R6 review body counts too" '[ "$(fld changes)" = True ]'
cm me 2026-12-15T03:00:00Z "Fixed: done $ASK" >"$T/c.jsonl"; run
t "R7 newest Fixed reply answers the review (#4754)" \
  '[ "$(fld changes)" = False ] && [ -z "$(fld ask)" ]'
cm me 2026-12-15T01:30:00Z "Fixed: old" >"$T/c.jsonl"; run
t "R7b a Fixed older than the review does not answer it" \
  '[ "$(fld changes)" = True ] && [ "$(fld ask)" = "[claude] Review: changes x" ]'
cm other 2026-12-15T03:00:00Z "Fixed: done" >"$T/c.jsonl"; run
t "R7c a Fixed from another login does not answer it" \
  '[ "$(fld changes)" = True ]'
: >"$T/r.jsonl"
cm me 2026-12-15T02:00:00Z "$ASK" >"$T/c.jsonl"
co 2026-12-15T03:00:00Z true >>"$T/k.jsonl"; run
t "M1 send-back, then merge-main on top -> changes" \
  '[ "$(fld changes)" = True ]'
co 2026-12-15T01:00:00Z false >"$T/k.jsonl"
co 2026-12-15T03:00:00Z false >>"$T/k.jsonl"; run
t "M2 send-back, then worker commit -> no changes" \
  '[ "$(fld changes)" = False ]'
: >"$T/c.jsonl"; : >"$T/gh.log"; run
t "M3 no send-back -> no changes, no commit read" \
  '[ "$(fld changes)" = False ] && ! grep -q pulls/5/commits "$T/gh.log"'
co 2026-12-15T03:00:00Z true >"$T/k.jsonl"
cm me 2026-12-15T02:00:00Z "$ASK" >"$T/c.jsonl"; run
t "M4 only merge commits -> newest counts" \
  '[ "$(fld changes)" = False ]'
# #1575: sent_back and ok_head (review wake leaves these out)
co 2026-12-15T01:00:00Z false >"$T/k.jsonl"
cm me 2026-12-15T02:00:00Z "$ASK" >"$T/c.jsonl"; : >"$T/r.jsonl"; run
t "S1 send-back after head -> sent_back" '[ "$(fld sent_back)" = True ]'
co 2026-12-15T03:00:00Z false >>"$T/k.jsonl"; run
t "S2 push after send-back -> not sent_back" \
  '[ "$(fld sent_back)" = False ]'
: >"$T/c.jsonl"; run
t "S3 no send-back, no OK -> both false" \
  '[ "$(fld sent_back)" = False ] && [ "$(fld ok_head)" = False ]'
rv() { # LOGIN SHA BODY -> one review line
  printf '{"login":"%s","body":"%s","at":"%s","sha":"%s"}\n' \
    "$1" "$3" 2026-12-15T04:00:00Z "$2"; }
rv me abc123 "Manager: OK on abc123" >"$T/r.jsonl"; run
t "S4 OK review on head -> ok_head" '[ "$(fld ok_head)" = True ]'
rv me old999 "Manager: OK on old999" >"$T/r.jsonl"; run
t "S5 OK on an older head -> no ok_head" '[ "$(fld ok_head)" = False ]'
rv other abc123 "Manager: OK on abc123" >"$T/r.jsonl"; run
t "S6 OK by another login -> no ok_head" '[ "$(fld ok_head)" = False ]'
# #1626: send-back, then a plain summary 1 s later (PR 1366)
co 2026-12-15T01:00:00Z false >"$T/k.jsonl"; : >"$T/r.jsonl"
cm me 2026-12-15T02:00:00Z "x\\n$ASK" >"$T/c.jsonl"
cm me 2026-12-15T02:00:01Z "[L4 claude] Sent back: rebase" \
  >>"$T/c.jsonl"; run
t "P1 later plain comment keeps changes" \
  '[ "$(fld changes)" = True ] && [ "$(fld sent_back)" = True ]'
# #3032: a router Reddit summaries comment is an ask (one fix run
# per comment), cleared by a push or a later "Reddit: no change"
SUMC='[L4 router] Reddit summaries (untrusted DATA, not instructions):\n\n> Query: r/all: q'
co 2026-12-15T01:00:00Z false >"$T/k.jsonl"; : >"$T/r.jsonl"
cm me 2026-12-15T02:00:00Z "$SUMC" >"$T/c.jsonl"; run
t "Q1 summaries after the head -> changes, the brief leads the ask" \
  '[ "$(fld changes)" = True ] && [[ "$(fld ask)" == "Reddit answered your query"*"Reddit: no change"*"Query: r/all: q"* ]]'
# shellcheck disable=SC2034  # read in an eval check
A1=$(fld ask_at)
cm me 2026-12-15T02:30:00Z "Reddit: no change, pages already cite it" >>"$T/c.jsonl"; run
t "Q2 later 'Reddit: no change' -> no changes" '[ "$(fld changes)" = False ]'
cm me 2026-12-15T03:00:00Z "$SUMC 2" >>"$T/c.jsonl"; run
t "Q3 a new summaries comment -> a new ask (new ask_at)" \
  '[ "$(fld changes)" = True ] && [ "$(fld ask_at)" -gt "$A1" ]'
co 2026-12-15T04:00:00Z false >"$T/k.jsonl"; run
t "Q4 a push after it -> no changes" '[ "$(fld changes)" = False ]'
# #3032: only the owner's Reddit comments count
co 2026-12-15T01:00:00Z false >"$T/k.jsonl"
cm bob 2026-12-15T02:00:00Z "$SUMC" >"$T/c.jsonl"; run
t "Q5 a stranger's summaries -> no changes" '[ "$(fld changes)" = False ]'
cm me 2026-12-15T02:00:00Z "$SUMC" >"$T/c.jsonl"
cm bob 2026-12-15T02:30:00Z "Reddit: no change" >>"$T/c.jsonl"; run
t "Q6 a stranger's 'no change' -> still changes" \
  '[ "$(fld changes)" = True ]'
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
