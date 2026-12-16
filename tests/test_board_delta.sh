#!/usr/bin/env bash
# Tests #813: a cold board read refreshes only the cards changed since the
# copy (delta), and fetches everything when the copy's last full fetch is
# old or on --full. Fake gh with a world file and a log of the queries.
# Usage: bash tests/test_board_delta.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/state GH=$T/gh BOARD_CONFIG=$T/board.env
export BOARD_SEEN=$T/seen.json BOARD_SNAPSHOT=$T/snap
export SECRETARY_DB=$T/none.db STATE_DIR=$T/sd
mkdir -p "$T/sd"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }

# world.json: {"cards": {"N": [status, title]}, "gone": [N..], "fail": bool}
cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys
T = os.path.dirname(os.path.abspath(__file__))
a = sys.argv[1:]
w = json.load(open(T + "/world.json"))
q = a[a.index("-f") + 1] if "-f" in a else ""
if a[:2] != ["api", "graphql"]:
    sys.exit(1)
def node(n, st, title):
    return {"number": n, "title": title, "state": "OPEN",
            "labels": {"nodes": []}, "issueFieldValues": {"nodes": []},
            "projectItems": {"nodes": [] if n in w["gone"] else [{
                "id": "I%d" % n, "updatedAt": "u2", "isArchived": False,
                "project": {"number": 1}, "fieldValueByName": {"name": st}, "agent": None}]}}
if 'field(name:"Status")' in q and "items(" not in q:
    open(T + "/log", "a").write("status\n")
    p = {"id": "P", "field": {"id": "F", "options": [
        {"id": "o%d" % i, "name": n} for i, n in enumerate(["Queued", "Now", "Verify", "Done"])]}}
    print(json.dumps({"data": {"viewer": {"projectV2": p}}}))
elif "filterBy" in q:
    open(T + "/log", "a").write("delta\n")
    if w.get("fail"):
        print("boom", file=sys.stderr); sys.exit(1)
    nodes = [node(int(n), s, t) for n, (s, t) in w["changed"].items()]
    print(json.dumps({"data": {"repository": {"issues": {
        "pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": nodes}}}}))
else:
    open(T + "/log", "a").write("full\n")
    nodes = [{"id": "I%s" % n, "updatedAt": "u1", "fieldValueByName": {"name": s},
              "agent": None, "content": {"number": int(n), "title": t, "state": "OPEN",
              "labels": {"nodes": []}, "issueFieldValues": {"nodes": []}}}
             for n, (s, t) in w["cards"].items()]
    nodes.append({"id": "D", "updatedAt": "u1", "fieldValueByName": {"name": "Now"},
                  "content": {"title": "draft"}})
    print(json.dumps({"data": {"viewer": {"projectV2": {"items": {
        "pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": nodes}}}}}))
STUB
chmod +x "$T/gh"
B="python3 -I $ROOT/tools/board"
world() { echo "$1" > "$T/world.json"; }
calls() { sort "$T/log" 2>/dev/null | uniq -c | tr -s ' ' | tr '\n' ';'; }
reset() { : > "$T/log"; }
stale() { touch -d '10 minutes ago' "$T/state/cards-v2.json"; }
setcopy() {  # $1 key, $2 seconds ago
  python3 - "$T/state/cards-v2.json" "$1" "$2" <<'PY'
import json, sys, time
d = json.load(open(sys.argv[1])); d[sys.argv[2]] = int(time.time()) - int(sys.argv[3])
json.dump(d, open(sys.argv[1], "w"))
PY
}

world '{"cards": {"1": ["Now","one"], "2": ["Verify","two"], "3": ["Verify","three"]}, "gone": [], "changed": {}}'
out=$($B list); first=$(calls)
check "D1 first read: full fetch" 'echo "$first" | grep -q "full" && ! echo "$first" | grep -q delta && echo "$out" | grep -qx "#1 \[Now\] one"'

# D2: 2 moved Now->Verify..Done, 4 is new, 1 unchanged; only the delta runs
world '{"cards": {}, "gone": [], "changed": {"2": ["Done","two"], "4": ["Now","four"]}}'
stale; reset
out=$($B list); c=$(calls)
check "D2 cold read after a copy: delta only, no full fetch" 'echo "$c" | grep -q delta && ! echo "$c" | grep -q full'
check "D3 delta moves card #2, adds #4, keeps #1 #3 and the draft" 'echo "$out" | grep -qx "#2 \[Done\] two" && echo "$out" | grep -qx "#4 \[Now\] four" && echo "$out" | grep -qx "#1 \[Now\] one" && echo "$out" | grep -qx "#3 \[Verify\] three" && echo "$out" | grep -qx "#? \[Now\] draft" && ! echo "$out" | grep -q "^#2 \[Verify\]"'

# D4: a card that left the project drops out on the next delta
world '{"cards": {}, "gone": [3], "changed": {"3": ["Verify","three"]}}'
stale; reset
out=$($B list)
check "D4 card that left the project (or was archived) is dropped" '! echo "$out" | grep -q "^#3 " && echo "$out" | grep -q "^#1 "'

# D5: the full fetch is the truth: last full older than the age limit
world '{"cards": {"1": ["Now","one"], "5": ["Now","five"]}, "gone": [], "changed": {}}'
setcopy full 90000; stale; reset
out=$($B list); c=$(calls)
check "D5 last full fetch older than 24 h: full refetch, stale rows gone" 'echo "$c" | grep -q full && ! echo "$c" | grep -q delta && echo "$out" | grep -q "^#5 " && ! echo "$out" | grep -q "^#4 "'

# D6: --full skips the delta
stale; reset
out=$($B list --full); c=$(calls)
check "D6 --full: full fetch even with a young copy" 'echo "$c" | grep -q full && ! echo "$c" | grep -q delta'

# D7: a failing delta falls back to the full fetch
world '{"cards": {"1": ["Now","one"], "6": ["Now","six"]}, "gone": [], "changed": {}, "fail": true}'
stale; reset
out=$($B list 2>/dev/null); c=$(calls)
check "D7 delta query fails: full fetch, correct list" 'echo "$c" | grep -q full && echo "$out" | grep -q "^#6 "'

# D8: the delta keeps the full-fetch time, so the age limit still counts
world '{"cards": {}, "gone": [], "changed": {"1": ["Verify","one"]}}'
setcopy full 1000; stale; reset; $B list >/dev/null
f=$(python3 -c "import json,time; print(int(time.time()-json.load(open('$T/state/cards-v2.json'))['full']))")
check "D8 delta does not reset the full-fetch time" '[ "$f" -ge 1000 ] && [ "$f" -lt 1100 ]'

# D9: within the TTL nothing is fetched at all (as before)
reset; out=$($B list); c=$(calls)
check "D9 fresh copy: no gh call" '[ -z "$c" ]'
echo "passed $pass failed $fail"; [ "$fail" = 0 ]
