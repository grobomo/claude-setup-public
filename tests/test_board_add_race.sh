#!/usr/bin/env bash
# Tests #1510: a cards read that started before a `board add` and
# saves its copy after the add must not hide the new card from the
# next read (the router's) for a whole TTL. Fake gh: the reader's
# light pass runs a real `board add` (the race), then the card joins
# the world. Usage: bash tests/test_board_add_race.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/state GH=$T/gh BOARD_CONFIG=$T/board.env
export BOARD_SEEN=$T/seen.json BOARD_SNAPSHOT=$T/snap
export SECRETARY_DB=$T/none.db STATE_DIR=$T/sd BOARD_CARDS_TTL=120
export DUTY_LEDGER_OFF=1 B_ROOT=$ROOT
mkdir -p "$T/sd"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' >"$T/board.env"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
cat >"$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, subprocess, sys
T = os.path.dirname(os.path.abspath(__file__))
a = sys.argv[1:]
w = json.load(open(T + "/world.json"))
def save():
    json.dump(w, open(T + "/world.json", "w"))
if a[:2] == ["label", "create"] or a[:2] == ["project", "item-edit"]:
    sys.exit(0)
if a[:2] == ["issue", "create"]:
    w["cards"]["9"] = ["", "nine", "a", "a", a[a.index("--label", a.index("--label") + 1) + 1]]
    save(); print("https://x/O/R/issues/9"); sys.exit(0)
if a[:2] == ["project", "item-add"]:
    print(json.dumps({"id": "I9"})); sys.exit(0)
if a[:2] == ["project", "field-list"] or a[:2] == ["issue", "view"] or a[:2] == ["issue", "list"]:
    print("[]"); sys.exit(0)
q = a[a.index("-f") + 1] if "-f" in a else ""
if a[:2] != ["api", "graphql"]:
    sys.exit(0)
def labels(c):
    return {"nodes": [{"name": c[4]}] if len(c) > 4 else []}
if 'field(name:"Status")' in q and "items(" not in q:
    p = {"id": "P", "field": {"id": "F", "options": [
        {"id": "o%d" % i, "name": n} for i, n in enumerate(["Queued", "Now", "Verify", "Done"])]}}
    print(json.dumps({"data": {"viewer": {"projectV2": p}}}))
elif "issue(number" in q:
    import re
    nums = re.findall(r"issue\(number:(\d+)\)", q)
    rep = {"i" + n: {"number": int(n), "title": w["cards"][n][1], "labels": labels(w["cards"][n]),
                     "issueFieldValues": {"nodes": []}} for n in nums}
    print(json.dumps({"data": {"repository": rep}}))
elif "items(" in q:
    heavy = "labels(" in q
    nodes = []
    for n, c in w["cards"].items():
        cont = {"number": int(n), "state": "OPEN", "updatedAt": c[3]}
        if heavy:
            cont.update(title=c[1], labels=labels(c), issueFieldValues={"nodes": []})
        nodes.append({"id": "I" + n, "updatedAt": c[2], "fieldValueByName": {"name": c[0] or "Queued"},
                      "agent": None, "content": cont})
    print(json.dumps({"data": {"viewer": {"projectV2": {"items": {
        "pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": nodes}}}}}))
    if not heavy and os.path.exists(T + "/race"):  # the manager adds a card now
        os.remove(T + "/race")
        subprocess.run([sys.executable, "-I", os.environ["B_ROOT"] + "/tools/board", "add", "Queued",
                        "nine", "body", "--label", "worker-ok"], stdout=subprocess.DEVNULL,
                       stderr=open(T + "/add.err", "w"))
STUB
chmod +x "$T/gh"
B="python3 -I $ROOT/tools/board"
has9() { $B cards-json | python3 -c 'import json,sys; print(any(c["number"]==9 and c["status"]=="Queued" and "worker-ok" in c["labels"] for c in json.load(sys.stdin)))'; }
echo '{"cards": {"1": ["Now","one","a","a"]}}' >"$T/world.json"
$B cards-json >/dev/null
touch -d '10 minutes ago' "$T/state/cards-v2.json"
touch "$T/race"
$B cards-json >/dev/null  # reader: light pass, add happens, copy saved
check "R0 the add ran inside the read" '[ ! -e "$T/race" ] && grep -q nine "$T/world.json"'
check "R1 next cards-json (router) sees the added card with its label" '[ "$(has9)" = True ]'
sleep 2; $B cards-json >/dev/null
check "R2 a read with no write in between saves a fresh copy" '[ "$(stat -c %Y "$T/state/cards-v2.json")" -gt 1 ]'
echo "passed $pass failed $fail"; [ "$fail" = 0 ]
