#!/usr/bin/env bash
# shellcheck disable=SC2034  # old warnings in this file; only touched for SESSION_HEADLESS (#1833)
# #1833: the hook skips under a claude -p ancestor (a worker runs these tests); force "not headless".
export SESSION_HEADLESS=0
# Tests #751: `board list` reads the shared cards copy (#669) that
# cards-json uses. Same output from the copy as from a fetch, no gh
# call while fresh, a changing command drops it. Fake gh, no network.
# Usage: bash tests/test_board_list_cache.sh
# shellcheck disable=SC2016,SC2034  # vars are read inside eval
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
# GH_LIMIT_DIR in $T: the cache is on, but never the real state dir
export GH_LIMIT_DIR=$T/state GH=$T/gh BOARD_CONFIG=$T/board.env
export BOARD_SEEN=$T/seen.json BOARD_SNAPSHOT=$T/snap
export SECRETARY_DB=$T/none.db STATE_DIR=$T/sd
export NOW_GRACE_MIN=0 BOARD_GONE=$T/gone.json  # #968: moves at once
mkdir -p "$T/sd"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
echo '{"card": 4}' > "$T/sd/P0"  # #589: {p0-active} tag on #4
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }

# Fake gh: counts calls; one project page with tags, a draft, a closed card
cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys
T = os.path.dirname(os.path.abspath(__file__))
c = int(open(T + "/count").read()) if os.path.exists(T + "/count") else 0
open(T + "/count", "w").write(str(c + 1))
a = sys.argv[1:]
if a[:2] == ["project", "item-edit"] and os.environ.get("FAKE_FAIL_EDIT"):
    # #819: the Nth item-edit fails (gh error -> board dies mid-focus)
    e = int(open(T + "/edits").read()) + 1 if os.path.exists(T + "/edits") else 1
    open(T + "/edits", "w").write(str(e))
    if e == int(os.environ["FAKE_FAIL_EDIT"]):
        sys.exit("fake: item-edit failed")
def card(n, st, labels=(), agent=None, state="OPEN"):
    return {"id": "I%d" % n, "updatedAt": "u", "fieldValueByName": {"name": st},
            "agent": {"name": agent} if agent else None,
            "content": {"number": n, "title": "t%d" % n, "state": state,
                        "labels": {"nodes": [{"name": l} for l in labels]},
                        "issueFieldValues": {"nodes": []}}}
if a[:2] == ["api", "graphql"]:
    q = a[a.index("-f") + 1]
    if 'field(name:"Status")' in q:
        p = {"id": "P", "field": {"id": "F", "options": [
            {"id": "o%d" % i, "name": n} for i, n in
            enumerate(["Queued", "Now", "Verify", "Done"])]}}
    else:
        p = {"items": {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": [
            card(1, "Now", ["worker-ok"], "claude2"),
            card(2, "Verify", ["blocked", "P1"]),
            card(3, "Done", ["pinned"], state="CLOSED"),
            card(4, "Now", ["p0-of-9"]),
            card(5, None),  # no Status reads as Queued
            {"id": "D", "updatedAt": "u", "fieldValueByName": {"name": "Now"},
             "content": {"title": "draft"}}]}}
    if os.environ.get("FAKE_NO_DRAFT") and "items" in p:  # #819: sync-now tests
        p["items"]["nodes"] = [n for n in p["items"]["nodes"] if n["content"].get("number")]
    print(json.dumps({"data": {"viewer": {"projectV2": p}}}))
STUB
chmod +x "$T/gh"
B="python3 -I $ROOT/tools/board"
cnt() { cat "$T/count" 2>/dev/null || echo 0; }

# LC1/LC2: fetch, then the same list from the copy, no gh call
fresh=$($B list Now Verify Done); c1=$(cnt)
out=$($B list Now Verify Done); c2=$(cnt)
check "LC1 list from the copy == list from a fetch (tags, draft, order)" '[ "$out" = "$fresh" ] && echo "$out" | grep -qx "#1 \[Now\] t1 {claude2} {worker-ok}" && echo "$out" | grep -qx "#4 \[Now\] t4 {p0-of-9} {p0-active}" && echo "$out" | grep -qx "#? \[Now\] draft" && echo "$out" | grep -qx "#2 \[Verify\] t2 {blocked}"'
check "LC2 second list within TTL: no gh call at all" '[ "$c1" -gt 0 ] && [ "$c2" = "$c1" ]'
# LC3: every status, and the old #669 list file is not used
out=$($B list); all=$(BOARD_CARDS_TTL=0 $B list)
check "LC3 list with no status from the copy == fresh fetch" '[ "$out" = "$all" ] && echo "$out" | grep -qx "#5 \[Queued\] t5"'

# LC4: cards-json from the copy (written by list) == a fresh cards-json
c3=$(cnt); out=$($B cards-json); c4=$(cnt)
fj=$(BOARD_CARDS_TTL=0 $B cards-json)
check "LC4 cards-json reuses the copy list wrote, same JSON as a fetch, no draft" '[ "$c4" = "$c3" ] && [ "$out" = "$fj" ] && ! echo "$out" | grep -q draft && echo "$out" | grep -q "\"number\": 3, \"status\": \"Done\", \"prio\": 3, \"pin\": true, \"state\": \"CLOSED\""'

# LC5: a changing command drops the copy; the next list fetches again
had=$([ -e "$T/state/cards-v2.json" ] && echo y)
$B now "x" >/dev/null 2>&1; c5=$(cnt)
gone=$([ "$(stat -c %Y "$T/state/cards-v2.json")" = 0 ] && echo y)  # #792: kept, but stale
out=$($B list Now); c6=$(cnt)
check "LC5 a changing command makes the copy stale; next list fetches" '[ "$had$gone" = yy ] && [ "$c6" -gt "$c5" ]'

# LC6: an old-shape copy (#669 plain list) or junk: fetch, no crash
echo '[{"number": 99}]' > "$T/state/cards-v2.json"; c7=$(cnt)
out=$($B list Now 2>&1); c8=$(cnt)
check "LC6 old-shape copy is refetched, not shown" '[ "$c8" -gt "$c7" ] && ! echo "$out" | grep -q 99 && echo "$out" | grep -q "^#1 "'
echo 'not json' > "$T/state/cards-v2.json"
out=$($B list Now 2>&1); rc=$?
check "LC7 junk copy: list still works" '[ $rc = 0 ] && echo "$out" | grep -q "^#1 "'

# LC8: TTL 0 keeps the old behaviour (fetch every time, no file)
rm -f "$T/state/cards-v2.json"; c9=$(cnt)
out=$(BOARD_CARDS_TTL=0 $B list Now; BOARD_CARDS_TTL=0 $B list Now); c10=$(cnt)
check "LC8 TTL 0: every list fetches, no copy written" '[ "$c10" -ge $((c9+4)) ] && [ ! -e "$T/state/cards-v2.json" ]'
# LC9: a changing command also drops an old #669 cards.json (older
# boards may still read it during a deploy)
echo '[]' > "$T/state/cards.json"; $B now "x" >/dev/null 2>&1
out=$(ls "$T/state")
check "LC9 a changing command drops the old cards.json too" '[ ! -e "$T/state/cards.json" ]'

# #819: a sync-now that moves nothing keeps the copy fresh (it used to
# make every next reader refetch); one that moves a card makes it stale
export BOARD_PRIOR=$T/prior.json BOARD_QA=$T/qa.tsv FAKE_NO_DRAFT=1
$B list Now >/dev/null; m0=$(stat -c %Y "$T/state/cards-v2.json")
printf '1 claude2\n' > "$T/now.txt"
out=$(BOARD_NOW="cat $T/now.txt" $B sync-now 2>&1); m1=$(stat -c %Y "$T/state/cards-v2.json")
check "LC10 sync-now, nothing to move: copy kept fresh (#819)" '[ "$m1" = "$m0" ] && [ "$m0" != 0 ] && [ "$out" = "Now: #1 #4" ]'
printf '5 claude\n' > "$T/now.txt"
out=$(BOARD_NOW="cat $T/now.txt" $B sync-now 2>&1); m2=$(stat -c %Y "$T/state/cards-v2.json")
check "LC11 sync-now that moves a card: copy stale (#819)" '[ "$m2" = 0 ] && echo "$out" | grep -q "#5 -> Now (focus)"'
# LC12: sync-now dies halfway (its 2nd write fails) after one write
# went out: the copy must still go stale (focus never returned "moved")
$B list Now >/dev/null; m3=$(stat -c %Y "$T/state/cards-v2.json")
printf '5 claude\n' > "$T/now.txt"; rm -f "$T/edits"
out=$(FAKE_FAIL_EDIT=2 BOARD_NOW="cat $T/now.txt" $B sync-now 2>&1); rc=$?
m4=$(stat -c %Y "$T/state/cards-v2.json")
check "LC12 sync-now dies after a write: copy stale anyway (#819)" '[ $rc != 0 ] && [ "$m3" != 0 ] && [ "$m4" = 0 ] && [ "$(cat $T/edits)" = 2 ]'
# #839: unchanged task lines + fresh copy: no gh call at all; a needed
# move reads live once (the copy is only a pre-check, never the writer)
export FAKE_NO_DRAFT=1
printf '1 claude2\n' > "$T/now.txt"; $B list Now >/dev/null; c0=$(cnt)
out=$(BOARD_NOW="cat $T/now.txt" $B sync-now 2>&1); c1=$(cnt)
check "LC14 sync-now, lines unchanged, copy fresh: 0 gh calls (#839)" '[ "$c1" = "$c0" ] && [ "$out" = "Now: #1 #4" ]'
printf '5 claude\n' > "$T/now.txt"; $B list Now >/dev/null; c0=$(cnt)
out=$(BOARD_NOW="cat $T/now.txt" $B sync-now 2>&1); c1=$(cnt)
check "LC15 sync-now with a move: live read, writes (#839)" '[ "$c1" -gt "$c0" ] && echo "$out" | grep -q "#5 -> Now (focus)"'
unset FAKE_NO_DRAFT
# #1186: stale only after a real write. verify on a card already in
# Verify writes nothing: copy kept; verify that moves a card: stale
export FAKE_NO_DRAFT=1
$B list Now >/dev/null; v0=$(stat -c %Y "$T/state/cards-v2.json")
out=$($B verify 2 --no-test "x" 2>&1); v1=$(stat -c %Y "$T/state/cards-v2.json")
check "LC16 verify on a card already in Verify: copy kept (#1186)" '[ "$v1" = "$v0" ] && [ "$v0" != 0 ]'
$B list Now >/dev/null
out=$($B verify 1 --no-test "x" 2>&1); v2=$(stat -c %Y "$T/state/cards-v2.json")
check "LC17 verify that moves a card: copy stale (#1186)" '[ "$v2" = 0 ]'
$B list Now >/dev/null
out=$($B move 1 Queued 2>&1); v3=$(stat -c %Y "$T/state/cards-v2.json")
check "LC18 move: copy stale (#1186)" '[ "$v3" = 0 ]'
unset FAKE_NO_DRAFT
# LC13: is_write, the choke point sync-now relies on (#819)
out=$(python3 -I - "$ROOT/tools" <<'PY'
import sys, importlib.machinery as m, importlib.util as u
sys.path.insert(0, sys.argv[1])
l = m.SourceFileLoader("board", sys.argv[1] + "/board")
b = u.module_from_spec(u.spec_from_loader("board", l)); l.exec_module(b)
W = [["project", "item-edit", "--id", "x"], ["api", "graphql", "-f", "query=mutation{x}"],
     ["issue", "close", "1"], ["api", "-X", "PATCH", "x"], ["label", "create", "y"]]
R = [["api", "graphql", "-f", "query=query{x}"], ["project", "item-list", "1"],
     ["issue", "view", "1"], ["api", "repos/x"], ["pr", "checks", "1"]]
print(all(b.is_write(x) for x in W) and not any(b.is_write(x) for x in R))
PY
)
check "LC13 is_write: mutations/edits/unknown yes, reads no" '[ "$out" = True ]'

# #792: slow gh. A reader with BOARD_STALE_OK=1 shows the last copy, labelled,
# within its timeout; the refresh goes on in the background.
$B list Now >/dev/null  # fresh copy
python3 - "$T/state/cards-v2.json" <<'PY'
import json, sys, time
d = json.load(open(sys.argv[1])); d["t"] = int(time.time()) - 600
json.dump(d, open(sys.argv[1], "w"))
PY
touch -d '2 minutes ago' "$T/state/cards-v2.json"  # older than the 30 s TTL
sed -i 's|^import json, os, sys$|import json, os, sys, time\nif os.path.exists(os.path.dirname(os.path.abspath(__file__)) + "/slow"): time.sleep(3)|' "$T/gh"
touch "$T/slow"; export BOARD_STALE_WAIT=1
s=$(date +%s%N)
out=$(BOARD_STALE_OK=1 $B list Now 2>&1); e=$(date +%s%N)
check "SW1 slow gh: stale copy shown with its label, in time" '[ $(( (e - s) / 1000000 )) -lt 2500 ] && [ "$(echo "$out" | head -n 1)" = "(copy 10 min old)" ] && echo "$out" | grep -qx "#1 \[Now\] t1 {claude2} {worker-ok}"'
# without BOARD_STALE_OK the reader still waits for a full fetch (#1603: it joins the refresh already running, so the wait can be under 3 s)
s=$(date +%s%N); out=$($B list Now 2>&1); e=$(date +%s%N)
check "SW2 no BOARD_STALE_OK: waits for the fetch, no label" '[ $(( (e - s) / 1000000 )) -gt 1000 ] && ! echo "$out" | grep -q "copy"'
# the show-session-facts hook: copy shown, never "could not read it"
touch -d '2 minutes ago' "$T/state/cards-v2.json"; rm -f "$T/state/cards-v2.json.refresh"
mkdir -p "$T/p"
out=$(PROJECT_DIR=$T/p BOARD_CMD="$ROOT/tools/board" sh "$ROOT/modules/claude/continuous-work/show-session-facts.sh" 2>&1)
check "SW3 hook: slow gh -> stale copy with label, not 'could not read it'" 'echo "$out" | grep -q "(copy [0-9]* min old)" && echo "$out" | grep -q "#1 \[Now\]" && ! echo "$out" | grep -q "could not read"'
sleep 8  # the background refresh ends (2 slow calls)
rm "$T/slow"; out=$(BOARD_STALE_OK=1 $B list Now 2>&1)
check "SW4 after the background refresh the copy is fresh: no label" '! echo "$out" | grep -q "copy" && echo "$out" | grep -q "^#1 "'
# #842: two tick tools read the board 60 s apart. TTL 30 s: two gh
# reads. BOARD_CARDS_TTL=120: one. A write in between: two again.
# #4913: cards-json defaults to 300 s, so the 30 s case sets
# BOARD_CARDS_JSON_TTL=30; T4913 checks the 300 s default.
# The .wrote stamp is backdated too: no write since the copy.
$B cards-json >/dev/null; touch -d '60 seconds ago' "$T/state/cards-v2.json"; touch -d '90 seconds ago' "$T/state/cards-v2.json.wrote"
a=$(cnt); BOARD_CARDS_JSON_TTL=30 $B cards-json >/dev/null; b=$(cnt)
touch -d '60 seconds ago' "$T/state/cards-v2.json"; touch -d '90 seconds ago' "$T/state/cards-v2.json.wrote"
BOARD_CARDS_TTL=120 $B cards-json >/dev/null; c=$(cnt)
BOARD_CARDS_TTL=120 $B now "y" >/dev/null 2>&1; d=$(cnt)
BOARD_CARDS_TTL=120 $B cards-json >/dev/null; e=$(cnt)
check "T842 60 s old: TTL 30 refetches, TTL 120 reuses, a write refetches" '[ "$b" -gt "$a" ] && [ "$c" = "$b" ] && [ "$e" -gt "$d" ]'
touch -d '60 seconds ago' "$T/state/cards-v2.json"; touch -d '90 seconds ago' "$T/state/cards-v2.json.wrote"
f=$(cnt); $B cards-json >/dev/null; g=$(cnt)
check "T4913 cards-json default reuses a 60 s copy" '[ "$g" = "$f" ]'

echo "passed $pass failed $fail"; [ "$fail" = 0 ]
