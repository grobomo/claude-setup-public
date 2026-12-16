#!/usr/bin/env bash
# Tests #813: a cold board read takes a cheap pass over all cards and
# fetches the heavy fields only for cards changed since the copy (delta),
# and fetches everything when the copy's last full fetch is old or on
# --full. Fake gh with a world file and a log of the queries.
# Usage: bash tests/test_board_delta.sh
# shellcheck disable=SC2034  # out, c, f, first are read inside check's eval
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

# world.json: {"cards": {"N": [status, title, itemUpdated, issueUpdated]}, "fail": bool}
cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, re, sys
T = os.path.dirname(os.path.abspath(__file__))
a = sys.argv[1:]
w = json.load(open(T + "/world.json"))
q = a[a.index("-f") + 1] if "-f" in a else ""
if a[:2] != ["api", "graphql"]:
    sys.exit(1)
def log(x):
    open(T + "/log", "a").write(x + "\n")
def content(n, t, iu, heavy):
    c = {"number": int(n), "state": "OPEN", "updatedAt": iu}
    if heavy:
        c.update(title=t, labels={"nodes": []}, issueFieldValues={"nodes": []})
    return c
def page(nodes):
    print(json.dumps({"data": {"viewer": {"projectV2": {"items": {
        "pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": nodes}}}}}))
if 'field(name:"Status")' in q and "items(" not in q:
    log("status")
    p = {"id": "P", "field": {"id": "F", "options": [
        {"id": "o%d" % i, "name": n} for i, n in enumerate(["Queued", "Now", "Verify", "Done"])]}}
    print(json.dumps({"data": {"viewer": {"projectV2": p}}}))
elif "issue(number" in q:
    nums = re.findall(r"issue\(number:(\d+)\)", q)
    log("heavy:" + ",".join(sorted(nums)))
    if w.get("fail"):
        print("boom", file=sys.stderr); sys.exit(1)
    rep = {"i" + n: {"number": int(n), "title": w["cards"][n][1], "labels": {"nodes": []},
                     "issueFieldValues": {"nodes": []}} for n in nums}
    print(json.dumps({"data": {"repository": rep}}))
elif "items(" in q:
    heavy = "labels(" in q
    log("full" if heavy else "light")
    if not heavy and w.get("fail"):
        print("boom", file=sys.stderr); sys.exit(1)
    nodes = [{"id": "I%s" % n, "updatedAt": c[2], "fieldValueByName": {"name": c[0]}, "agent": None,
              "content": content(n, c[1], c[3], heavy)} for n, c in w["cards"].items()]
    nodes.append({"id": "D", "updatedAt": "u1", "fieldValueByName": {"name": "Now"},
                  "content": {"title": "draft"}})
    page(nodes)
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

world '{"cards": {"1": ["Now","one","a","a"], "2": ["Verify","two","a","a"], "3": ["Verify","three","a","a"]}}'
out=$($B list); first=$(calls)
check "D1 first read: full fetch" 'echo "$first" | grep -q "full" && ! echo "$first" | grep -q light && echo "$out" | grep -qx "#1 \[Now\] one"'

# D2: #2 moved (item changed, issue NOT), #4 is new, #3 left, #1 unchanged
world '{"cards": {"1": ["Now","one","a","a"], "2": ["Done","two","b","a"], "4": ["Now","four","b","b"]}}'
stale; reset
out=$($B list); c=$(calls)
check "D2 cold read after a copy: light pass + heavy only for #2 and #4, no full" 'echo "$c" | grep -q "light" && echo "$c" | grep -q "heavy:2,4" && ! echo "$c" | grep -q full'
check "D3 Status move without an issue change shows; new card added; unchanged kept; draft kept" 'echo "$out" | grep -qx "#2 \[Done\] two" && echo "$out" | grep -qx "#4 \[Now\] four" && echo "$out" | grep -qx "#1 \[Now\] one" && echo "$out" | grep -qx "#? \[Now\] draft" && ! echo "$out" | grep -q "^#2 \[Verify\]"'

# D4: a card that left the project or was archived is dropped (not in the pass)
check "D4 card that left the project (or was archived) is dropped" '! echo "$out" | grep -q "^#3 " && echo "$out" | grep -q "^#1 "'

# D4b: only the issue changed (new title): heavy for that card alone
world '{"cards": {"1": ["Now","one renamed","a","c"], "2": ["Done","two","b","a"], "4": ["Now","four","b","b"]}}'
stale; reset
out=$($B list); c=$(calls)
check "D4b issue changed, item not: that card is refreshed alone" 'echo "$c" | grep -q "heavy:1;" && echo "$out" | grep -qx "#1 \[Now\] one renamed"'

# D4c: nothing changed: light pass only, no heavy query
stale; reset
out=$($B list); c=$(calls)
check "D4c nothing changed: light pass only" 'echo "$c" | grep -q light && ! echo "$c" | grep -q heavy && ! echo "$c" | grep -q full'

# D5: the full fetch is the truth: last full older than the age limit
world '{"cards": {"1": ["Now","one","a","a"], "5": ["Now","five","a","a"]}}'
setcopy full 90000; stale; reset
out=$($B list); c=$(calls)
check "D5 last full fetch older than 24 h: full refetch, stale rows gone" 'echo "$c" | grep -q full && ! echo "$c" | grep -q light && echo "$out" | grep -q "^#5 " && ! echo "$out" | grep -q "^#4 "'

# D6: --full skips the delta
stale; reset
out=$($B list --full); c=$(calls)
check "D6 --full: full fetch even with a young copy" 'echo "$c" | grep -q full && ! echo "$c" | grep -q light'

# D7: a failing delta falls back to the full fetch
world '{"cards": {"1": ["Now","one","a","a"], "6": ["Now","six","a","a"]}, "fail": true}'
stale; reset
out=$($B list 2>/dev/null); c=$(calls)
check "D7 delta query fails: full fetch, correct list" 'echo "$c" | grep -q full && echo "$out" | grep -q "^#6 "'

# D8: the delta keeps the full-fetch time, so the age limit still counts
world '{"cards": {"1": ["Verify","one","z","a"], "6": ["Now","six","a","a"]}}'
setcopy full 1000; stale; reset; $B list >/dev/null
f=$(python3 -c "import json,time; print(int(time.time()-json.load(open('$T/state/cards-v2.json'))['full']))")
check "D8 delta does not reset the full-fetch time" '[ "$f" -ge 1000 ] && [ "$f" -lt 1100 ]'

# D9: within the TTL nothing is fetched at all (as before)
reset; out=$($B list); c=$(calls)
check "D9 fresh copy: no gh call" '[ -z "$c" ]'

# D10: --time is a dry run: prints timings, leaves the copy alone
before=$(cksum < "$T/state/cards-v2.json"); reset
out=$($B list --time)
check "D10 list --time prints the three timings and saves nothing" 'echo "$out" | grep -q "^light pass: " && echo "$out" | grep -q "^full read" && [ "$before" = "$(cksum < "$T/state/cards-v2.json")" ]'

# D11: `board --full` alone prints usage (status 2), no IndexError
reset; out=$($B --full 2>&1); rc=$?
check "D11 board --full alone: usage, exit 2, no traceback" '[ "$rc" = 2 ] && ! echo "$out" | grep -q Traceback'
# D12 (#824): a delta pass far shorter than the last full read (a
# partial page) is not saved: a full re-read follows, and n_full resets
world '{"cards": {"1": ["Now","one","a","a"], "2": ["Verify","two","a","a"], "3": ["Verify","three","a","a"]}}'
$B list --full >/dev/null
python3 - "$T/state/cards-v2.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["n_full"] = 20
json.dump(d, open(sys.argv[1], "w"))
PY
stale; reset
out=$($B list 2>/dev/null); c=$(calls)
n=$(python3 -c "import json; print(json.load(open('$T/state/cards-v2.json'))['n_full'])")
check "D12 delta far shorter than the last full read: full re-read" 'echo "$c" | grep -q full && echo "$out" | grep -c "^#" | grep -qx 4 && [ "$n" = 4 ]'
# D13: a delta of normal size keeps n_full (here 4 cards, copy says 4)
stale; reset
out=$($B list 2>/dev/null); c=$(calls)
check "D13 delta of normal size: no full read" 'echo "$c" | grep -q light && ! echo "$c" | grep -q full'
echo "passed $pass failed $fail"; [ "$fail" = 0 ]
