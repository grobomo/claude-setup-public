#!/usr/bin/env bash
# Tests #669: secondary-rate-limit backoff (tools/gh_limit.py), the shared
# cards-json copy (tools/board), tools/gh-limit-check. Fake gh, no network, no sleeping.
# Usage: bash tests/test_gh_limit.sh
# shellcheck disable=SC2016,SC2034
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/state GH_LIMIT_SLEEP_LOG=$T/sleeps GH=$T/gh BOARD_CONFIG=$T/board.env
export BOARD_SEEN=$T/seen.json BOARD_SNAPSHOT=$T/snap SECRETARY_DB=$T/none.db STATE_DIR=$T/sd
mkdir -p "$T/sd"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fail=$fail; fi; }
n() { wc -l < "$1" 2>/dev/null || echo 0; }

# Fake gh: counts calls in $T/count; FAKE_LIMIT=N: first N calls answer 403 secondary limit.
cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys
T = os.path.dirname(os.path.abspath(__file__))
c = int(open(T + "/count").read()) if os.path.exists(T + "/count") else 0
open(T + "/count", "w").write(str(c + 1))
a = sys.argv[1:]
if c < int(os.environ.get("FAKE_LIMIT", "0")):
    print("gh: You have exceeded a secondary rate limit. Please wait a few minutes before you try again. (HTTP 403) " + os.environ.get("FAKE_HINT", ""), file=sys.stderr); sys.exit(1)
if a[:2] == ["api", "rate_limit"]:
    print(json.dumps({"resources": {"graphql": {"limit": 5000, "remaining": int(os.environ.get("FAKE_REMAIN", "4000"))}, "core": {"limit": 5000, "remaining": int(os.environ.get("FAKE_CORE", "4000")), "reset": 0}}}))
elif a[:2] == ["api", "graphql"]:
    q = a[a.index("-f") + 1]
    if 'field(name:"Status")' in q:  # #751: the shared copy keeps the options
        print(json.dumps({"data": {"viewer": {"projectV2": {"id": "P", "field": {"id": "F", "options": [{"id": "o", "name": "Queued"}]}}}}})); sys.exit(0)
    items = {"items": {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": [
        {"id": "I1", "updatedAt": "x", "content": {"number": 7, "title": "t", "state": "OPEN", "labels": {"nodes": []}},
         "fieldValueByName": {"name": "Queued"}}]}}
    print(json.dumps({"data": {"viewer": {"projectV2": items}}}))
elif a[:2] == ["issue", "view"]:
    if os.environ.get("FAKE_STDOUT_LIMIT"):
        print("card text: secondary rate limit"); sys.exit(1)
    print("OPEN")
STUB
chmod +x "$T/gh"
reset() { rm -rf "$T/count" "$T/sleeps" "$T/state"; }
py() { python3 -I -c "import sys; sys.path.insert(0, '$ROOT/tools'); import gh_limit as g; r = g.run(['$T/gh', 'issue', 'view', '1'], caller='t'); print(r.returncode, r.stdout.strip(), r.stderr.strip()[:60])"; }

reset; out=$(py)
check "GL1 no limit: one call, no sleep" '[ "$(cat $T/count)" = 1 ] && [ ! -e $T/sleeps ] && [ "${out%% *}" = 0 ]'

reset; out=$(FAKE_LIMIT=1 py)
check "GL2 one 403: sleeps 60-90 s (jitter), retries once, then ok" '[ "$(cat $T/count)" = 2 ] && [ "${out%% *}" = 0 ] && awk "{exit !(\$1>=60 && \$1<=90)}" $T/sleeps'

reset; out=$(FAKE_LIMIT=99 py)
check "GL3 storm: always 403 -> 3 calls only (not endless), 2 sleeps, doubling, rc 1" '[ "$(cat $T/count)" = 3 ] && [ "$(n $T/sleeps)" = 2 ] && [ "${out%% *}" = 1 ] && awk "NR==2{exit !(\$1>=120)}" $T/sleeps'

reset; out=$(FAKE_LIMIT=1 FAKE_HINT="retry-after: 30" py)
check "GL4 honors retry-after 30 (30-45 s, not 60)" 'awk "{exit !(\$1>=30 && \$1<=45)}" $T/sleeps'

# the block is shared: after GL3 a new process fails fast or waits; it must not call gh while blocked longer than the cap
reset; FAKE_LIMIT=99 py >/dev/null; c0=$(cat "$T/count"); : > "$T/sleeps"
out=$(GH_LIMIT_MAX_SLEEP=5 py)
check "GL5 another tool during the block: rc 75, no gh call" '[ "${out%% *}" = 75 ] && [ "$(cat $T/count)" = "$c0" ]'

check "GL6 hit is logged for the health check" '[ "$(n $T/state/hits.tsv)" = 3 ]'

# health check
reset; out=$(FAKE_LIMIT=99 py >/dev/null; bash -c "$ROOT/tools/gh-limit-check" 2>&1); rc=$?
check "GL7 gh-limit-check warns after a hit (rc 1)" '[ $rc = 1 ] && echo "$out" | grep -q "secondary rate limit hit"'
reset; out=$(FAKE_REMAIN=900 "$ROOT/tools/gh-limit-check" 2>&1); rc=$?
check "GL8 gh-limit-check warns under 20% remaining" '[ $rc = 1 ] && echo "$out" | grep -q "under 20%"'
reset; out=$("$ROOT/tools/gh-limit-check" 2>&1); rc=$?
check "GL9 gh-limit-check ok when fine" '[ $rc = 0 ] && echo "$out" | grep -q "^ok"'
py >/dev/null; py >/dev/null; out=$("$ROOT/tools/gh-limit-check" --top)
check "GL10 --top counts calls per caller" 'echo "$out" | grep -q "t  issue view"'

# shared cards-json
reset; B="python3 -I $ROOT/tools/board"
$B cards-json >/dev/null; c1=$(cat "$T/count"); out=$($B cards-json); c2=$(cat "$T/count")
check "GL11 second cards-json within TTL: no new gh call, same JSON" '[ "$c2" = "$c1" ] && echo "$out" | grep -q "\"number\": 7"'
out=$(BOARD_CARDS_TTL=0 $B cards-json >/dev/null; BOARD_CARDS_TTL=0 $B cards-json >/dev/null); c3=$(cat "$T/count")
check "GL12 TTL 0: no cache, fetches again" '[ "$c3" -gt "$c2" ]'
$B cards-json >/dev/null; $B now "x" >/dev/null 2>&1; m=$(stat -c %Y "$T/state/cards-v2.json" 2>/dev/null)
check "GL13 a changing board command makes the shared copy stale (#792: kept, mtime 0)" '[ "$m" = 0 ]'
reset; FAKE_LIMIT=1 $B cards-json >/dev/null 2>&1; rc=$?
check "GL14 board cards-json rides out one secondary-limit 403" '[ $rc = 0 ] && [ -s $T/sleeps ]'
unset GH_LIMIT_DIR; out=$(GH=$T/gh python3 -I -c "import sys; sys.path.insert(0, '$ROOT/tools'); import gh_limit as g; print(g.ENABLED)")
check "GL15 fake GH without GH_LIMIT_DIR: state off (tests never touch the real dir)" '[ "$out" = False ]'
reset; out=$(FAKE_STDOUT_LIMIT=1 py)
check "GL16 rc 1, stdout says secondary rate limit, stderr does not: no retry" '[ "$(cat $T/count)" = 1 ] && [ ! -e $T/sleeps ] && [ "${out%% *}" = 1 ]'
reset; mkdir -p "$T/state"; export GH_LIMIT_DIR=$T/state
for i in $(seq 1 400); do echo "$i	old	issue view" >> "$T/state/calls.tsv"; done
sz=$(wc -c < "$T/state/calls.tsv"); first=$(tail -n1 "$T/state/calls.tsv")
out=$(GH_LIMIT_MAX_LOG_BYTES=$((sz-10)) py); sz2=$(wc -c < "$T/state/calls.tsv")
check "GL17 log over the cap: newest half kept, whole lines, newest line still there" '[ "$sz2" -lt $((sz*6/10)) ] && [ "$sz2" -gt $((sz*4/10)) ] && grep -qF "$first" $T/state/calls.tsv && ! grep -q "^1	old" $T/state/calls.tsv && ! ls $T/state/*.tmp >/dev/null 2>&1 && awk -F"\t" "NF!=3 && NF!=5{exit 1}" $T/state/calls.tsv && [ "$(tail -n1 $T/state/calls.tsv | awk -F"\t" "{print NF}")" = 5 ]'
reset; out=$(py); out=$(py)
check "GL18 log under the cap is not trimmed" '[ "$(n $T/state/calls.tsv)" = 2 ]'

# #819: who called board: subcommand and parent program in the log
pn() { python3 -I -c "import sys; sys.path.insert(0, '$ROOT/tools'); import gh_limit as g; print(g.program_name(sys.argv[1:]))" "$@"; }
out="$(pn python3 -I /x/tools/board list) $(pn /usr/bin/bash /x/tools/doing '#5 x') $(pn timeout -k 10 20 /x/board) $(pn bash -c 'a b') $(pn claude) $(pn env A=1 python3)"
check "GL19 program_name: script of an interpreter, None for wrappers and -c" '[ "$out" = "board doing None None claude None" ]'
reset; mkdir -p "$T/bin"
printf '#!/usr/bin/env bash\ntimeout 20 python3 -I %s cards-json >/dev/null\n' "$ROOT/tools/board" > "$T/bin/route-test-caller"
chmod +x "$T/bin/route-test-caller"; BOARD_CARDS_TTL=0 "$T/bin/route-test-caller"
out=$(cat "$T/state/calls.tsv")
check "GL20 board row: subcommand + parent program past timeout" 'awk -F"\t" "\$2==\"board\" && \$4==\"cards-json\" && \$5==\"route-test-caller\"{f=1} END{exit !f}" $T/state/calls.tsv'
now=$(date +%s); printf '%s\told\tapi graphql\n' "$now" >> "$T/state/calls.tsv"
out=$("$ROOT/tools/gh-limit-check" --by-parent 10)
check "GL21 --by-parent: calls/min per sub and parent; old rows show - <- ?" 'echo "$out" | grep -Eq "^ +0\.[0-9] +[0-9]+  board  api graphql  cards-json <- route-test-caller$" && echo "$out" | grep -q "old  api graphql  - <- ?"'
out=$("$ROOT/tools/gh-limit-check" --by-parent 0); rc=$?
check "GL22 --by-parent 0: usage, rc 2" '[ $rc = 2 ]'
# #1581: REST core alarm under 10%, names the top caller; hourly report ranks callers
reset; mkdir -p "$T/state"; now=$(date +%s)
{ for i in 1 2 3; do printf '%s\tmerge-loop\tapi repos\n' "$now"; done; printf '%s\tqa-notes\tapi repos\n' "$now"; printf '%s\told\tapi repos\n' "$((now-7200))"; } > "$T/state/calls.tsv"
out=$(FAKE_CORE=499 "$ROOT/tools/gh-limit-check" 2>&1); rc=$?
check "GL23 core 499/5000 (<10%): WARN rc 1, names merge-loop (3 calls)" '[ $rc = 1 ] && echo "$out" | grep -q "REST core remaining 499 of 5000 (under 10%).*top caller last hour: merge-loop (3 calls)"'
out=$(FAKE_CORE=500 "$ROOT/tools/gh-limit-check" 2>&1); rc=$?
check "GL24 core 500/5000 (exactly 10%): no core WARN" '[ $rc = 0 ] && ! echo "$out" | grep -q "REST core remaining"'
out=$("$ROOT/tools/gh-limit-check" --hourly 3)
check "GL25 --hourly: this hour ranks merge-loop before qa-notes; old row in its own hour" 'echo "$out" | grep -Eq "^[0-9-]+ [0-9]+:00 +4  3 merge-loop, 1 qa-notes$" && echo "$out" | grep -Eq " +1  1 old$"'
out=$("$ROOT/tools/gh-limit-check" --hourly x); rc=$?
check "GL26 --hourly x: usage, rc 2" '[ $rc = 2 ]'
# #3560: primary limit: block only the spent resource until its reset
cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys, time
T = os.path.dirname(os.path.abspath(__file__))
a = sys.argv[1:]
if a[:2] == ["api", "rate_limit"]:
    open(T + "/rl", "a").write("x\n")
    if os.environ.get("FAKE_RL_FAIL"):
        print("gh: boom", file=sys.stderr); sys.exit(1)
    rs = int(time.time()) + 600
    print(json.dumps({"resources": {
        "core": {"limit": 5000, "remaining": int(os.environ.get("FAKE_CORE", "0")), "reset": rs},
        "graphql": {"limit": 5000, "remaining": int(os.environ.get("FAKE_GQL", "100")), "reset": rs}}}))
    sys.exit(0)
open(T + "/calls", "a").write(" ".join(a) + "\n")
if os.environ.get("FAKE_PRIMARY") and (a[:1] == ["issue"] or a[:2] == ["api", "repos/o/r/issues"]):
    print("gh: API rate limit exceeded for user ID 1.", file=sys.stderr); sys.exit(1)
print("ok")
STUB
chmod +x "$T/gh"
pr() { python3 -I -c "import sys; sys.path.insert(0, '$ROOT/tools'); import gh_limit as g; r = g.run(['$T/gh'] + sys.argv[1:], caller='t'); print(r.returncode, r.stdout.strip(), r.stderr.strip()[:200])" "$@"; }
pc() { [ -e "$T/calls" ] && wc -l < "$T/calls" || echo 0; }
reset; rm -f "$T/calls" "$T/rl"
out=$(FAKE_PRIMARY=1 pr api repos/o/r/issues)
check "GL27 primary answer: failure returned, no sleep, no shared block, core block written" '[ "${out%% *}" = 1 ] && [ ! -e $T/sleeps ] && [ ! -e $T/state/blocked-until ] && [ -s $T/state/blocked-core ] && [ ! -e $T/state/blocked-graphql ]'
c0=$(pc)
out=$(pr api repos/o/r/pulls)
check "GL28 next REST call: rc 75 at once, names the reset time, no fake gh call" '[ "${out%% *}" = 75 ] && echo "$out" | grep -Eq "primary rate limit on core until [0-9:]+Z" && [ "$(pc)" = "$c0" ]'
out=$(pr api -X POST -H x:y repos/o/r/pulls)
check "GL29 REST call with flags is still REST: rc 75" '[ "${out%% *}" = 75 ]'
out=$(pr api graphql -f query=q); out2=$(pr issue list)
check "GL30 graphql api and issue list run: rc 0, no sleep" '[ "${out%% *}" = 0 ] && [ "${out2%% *}" = 0 ] && [ ! -e $T/sleeps ] && [ "$(pc)" = $((c0+2)) ]'
out=$(pr api rate_limit)
check "GL31 api rate_limit is never blocked" '[ "${out%% *}" = 0 ]'
echo $(( $(date +%s) - 5 )) > "$T/state/blocked-core"
out=$(pr api repos/o/r/pulls)
check "GL32 past the reset a REST call runs again" '[ "${out%% *}" = 0 ]'
reset; rm -f "$T/calls"
out=$(FAKE_PRIMARY=1 FAKE_CORE=100 FAKE_GQL=0 pr issue list); c0=$(pc)
out2=$(pr issue view 1); out3=$(pr api repos/o/r/pulls)
check "GL33 graphql spent: issue view rc 75, REST api runs" '[ "${out2%% *}" = 75 ] && echo "$out2" | grep -q "on graphql" && [ "${out3%% *}" = 0 ] && [ "$(pc)" = $((c0+1)) ] && [ ! -e $T/sleeps ]'
reset; rm -f "$T/calls"
out=$(FAKE_PRIMARY=1 FAKE_RL_FAIL=1 pr api repos/o/r/issues); out2=$(pr api repos/o/r/pulls); out3=$(pr issue list)
v=$(cat "$T/state/blocked-core"); d=$(awk -v v="$v" -v n="$(date +%s)" 'BEGIN{print v-n}')
check "GL34 failing rate_limit: REST blocked ~60 s, graphql runs" '[ "${out2%% *}" = 75 ] && [ "${out3%% *}" = 0 ] && [ "${d%.*}" -ge 55 ] && [ "${d%.*}" -le 61 ]'
reset; rm -f "$T/calls"
out=$(FAKE_PRIMARY=1 FAKE_CORE=100 FAKE_GQL=100 pr api repos/o/r/issues)
check "GL35 primary answer, nothing spent (#4577): graphql block only, no shared block, no sleep, no retry, hit says primary" '[ ! -e $T/sleeps ] && [ ! -e $T/state/blocked-until ] && [ -s $T/state/blocked-graphql ] && [ ! -e $T/state/blocked-core ] && [ "$(pc)" = 1 ] && tail -1 $T/state/hits.tsv | grep -q "primary$"'
out=$(pr api repos/o/r/pulls); out2=$(pr issue view 1)
check "GL35b after that: gh api PATH runs, graphql call rc 75" '[ "${out%% *}" = 0 ] && [ "${out2%% *}" = 75 ] && [ "$(pc)" = 2 ]'
# #3609: gh run/workflow/cache are REST: a core block stops them
for sc in run workflow cache; do
  reset; rm -f "$T/calls"; mkdir -p "$T/state"
  echo $(( $(date +%s) + 600 )) > "$T/state/blocked-core"
  out=$(pr $sc list)
  check "GL41 core block, no graphql block: $sc list rc 75, primary message, no gh call" '[ "${out%% *}" = 75 ] && [ ! -e $T/state/blocked-graphql ] && echo "$out" | grep -Eq "primary rate limit on core until [0-9:]+Z" && [ "$(pc)" = 0 ]'
done
reset; rm -f "$T/calls"; mkdir -p "$T/state"
echo $(( $(date +%s) + 600 )) > "$T/state/blocked-graphql"
out=$(pr run list); out2=$(pr issue list)
check "GL42 graphql block only: run list runs, issue list rc 75" '[ "${out%% *}" = 0 ] && [ "${out2%% *}" = 75 ] && [ "$(pc)" = 1 ]'
# #3601: primary hit keeps the top callers of the last hour, once per UTC hour
H=$T/state/hit-top; N0=1800000000  # 2027-01-15 08:00:00 UTC
hit() { GH_LIMIT_NOW=$1 FAKE_PRIMARY=1 pr api repos/o/r/issues >/dev/null; rm -f "$T/state/blocked-core"; }
reset; mkdir -p "$T/state"
{ for i in $(seq 1 30); do printf '%s\tboard\tissue view\n' "$((N0-60))"; done
  for i in $(seq 1 20); do printf '%s\tsecretary\tissue view\n' "$((N0-120))"; done
  for i in $(seq 1 5); do printf '%s\tshim\tissue view\n' "$((N0-30))"; done
  for i in $(seq 1 40); do printf '%s\told\tissue view\n' "$((N0-7200))"; done; } > "$T/state/calls.tsv"
hit $N0; f=$(ls $H 2>/dev/null | head -1)
check "GL36 primary hit: one hit-top file named by UTC hour, top 3 lines board 30, secretary 20, shim 5" '[ "$(ls $H | wc -l)" = 1 ] && [ "$f" = 2027-01-15T08 ] && [ "$(head -3 $H/$f | tr "\n" ",")" = "board 30,secretary 20,shim 5," ] && ! grep -q old $H/$f'
b=$(cat $H/$f); for i in $(seq 1 50); do printf '%s\tlate\tissue view\n' "$((N0+30))" >> "$T/state/calls.tsv"; done
hit $((N0+60))
check "GL37 second hit in the same hour: no second file, first one unchanged" '[ "$(ls $H | wc -l)" = 1 ] && [ "$(cat $H/$f)" = "$b" ]'
hit $((N0+3600))
check "GL38 hit in the next hour: second file" '[ "$(ls $H | wc -l)" = 2 ] && [ -e $H/2027-01-15T09 ]'
rm -rf "$H"; python3 -I -c "
import sys; sys.path.insert(0, '$ROOT/tools'); import gh_limit as g
g.note_hit('You have exceeded a secondary rate limit', 'x', ['issue','view'])"
check "GL39 secondary hit: no hit-top file" '[ ! -e $H ]'
mkdir -p "$H"; for i in $(seq 100 150); do : > "$H/2020-01-01T$i"; done
hit $N0
check "GL40 hit-top keeps only the newest 48 files" '[ "$(ls $H | wc -l)" = 48 ] && [ -e $H/2027-01-15T08 ] && [ ! -e $H/2020-01-01T100 ] && [ -e $H/2020-01-01T150 ]'
echo "passed $pass failed $fail"; [ "$fail" = 0 ]
