#!/usr/bin/env bash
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
$B now "x" >/dev/null 2>&1; c5=$(cnt); gone=$([ -e "$T/state/cards-v2.json" ] || echo y)
out=$($B list Now); c6=$(cnt)
check "LC5 a changing command drops the copy; next list fetches" '[ "$had$gone" = yy ] && [ "$c6" -gt "$c5" ]'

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
echo "passed $pass failed $fail"; [ "$fail" = 0 ]
