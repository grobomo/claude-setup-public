#!/usr/bin/env bash
# Tests #1339: `board verify N --no-test` reads the card with ONE
# GraphQL call (issue.projectItems), not a walk of the whole board;
# archived cards still come back (#802); a failed direct query falls
# back to the list; gh_limit backs off on "already exceeded".
# Fake gh (python), no network.
# Usage: bash tests/test_board_find_direct.sh
# shellcheck disable=SC2016,SC2034  # vars are read inside eval
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/state GH=$T/gh BOARD_CONFIG=$T/board.env
export BOARD_SEEN=$T/seen.json BOARD_SNAPSHOT=$T/snap BOARD_CARDS_TTL=0
export SECRETARY_DB=$T/none.db STATE_DIR=$T/sd QA_STATE=$T/qa
mkdir -p "$T/sd"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }

# Fake gh: issue 7 on project 1 (Queued), issue 8 archived on project 1,
# issue 9 only on ANOTHER owner's project 1. FAKE_DIRECT_FAIL=1: the
# direct query errors. Logs one line per call in $T/calls.
cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys
T = os.path.dirname(os.path.abspath(__file__))
a = sys.argv[1:]
def log(s):
    open(T + "/calls", "a").write(s + "\n")
ST = {"id": "F", "options": [{"id": "o%d" % k, "name": n} for k, n in
      enumerate(["Queued", "Now", "Verify", "Done"])]}
def item(n, arch, owner="me"):
    return {"id": "I%d" % n, "updatedAt": "x", "isArchived": arch,
            "project": {"id": "P", "number": 1, "owner": {"login": owner}, "field": ST},
            "fieldValueByName": {"name": "Queued"}, "agent": None}
if a[:2] == ["api", "graphql"]:
    q = a[a.index("-f") + 1]
    if "projectItems" in q:
        log("graphql direct")
        if os.environ.get("FAKE_DIRECT_FAIL"):
            sys.stderr.write("boom\n"); sys.exit(1)
        n = int([x for x in a if x.startswith("n=")][0][2:])
        nodes = {7: [item(7, False)], 8: [item(8, True)], 9: [item(9, False, "other")]}[n]
        print(json.dumps({"data": {"viewer": {"login": "Me"}, "repository": {"issue": {
            "number": n, "title": "t%d" % n, "state": "OPEN", "updatedAt": "x",
            "labels": {"nodes": []}, "projectItems": {"nodes": nodes}}}}}))
        sys.exit(0)
    if "mutation" in q:
        log("graphql mutation"); print(json.dumps({"data": {}})); sys.exit(0)
    if 'field(name:"Status")' in q:
        log("graphql status")
        p = {"id": "P", "field": ST}
    else:
        log("graphql items")
        p = {"items": {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": [
            {"id": "I7", "updatedAt": "x", "isArchived": False, "fieldValueByName": {"name": "Queued"},
             "content": {"number": 7, "title": "t7", "state": "OPEN", "labels": {"nodes": []}}}]}}
    print(json.dumps({"data": {"viewer": {"projectV2": p}}}))
elif a[:2] == ["project", "item-edit"]:
    log("edit " + a[a.index("--id") + 1])
else:
    log("other " + " ".join(a[:2]))
STUB
chmod +x "$T/gh"
B="python3 -I $ROOT/tools/board"
gql() { grep -c "^graphql\|^edit" "$T/calls" 2>/dev/null || echo 0; }

: > "$T/calls"
out=$($B verify 7 --no-test "QA note" 2>&1); rc=$?
check "F1 verify 7: ok, at most 2 GraphQL calls (find + set status)" '[ $rc = 0 ] && [ "$(gql)" -le 2 ] && grep -qx "edit I7" "$T/calls"'
check "F2 no walk of the board items" '! grep -q "graphql items" "$T/calls"'

: > "$T/calls"
out=$($B verify 8 --no-test "QA note" 2>&1); rc=$?
check "F3 archived card: unarchived and moved (#802)" '[ $rc = 0 ] && grep -qx "graphql mutation" "$T/calls" && grep -qx "edit I8" "$T/calls" && echo "$out" | grep -q "was archived"'

: > "$T/calls"
out=$($B verify 9 --no-test "QA note" 2>&1); rc=$?
check "F4 card only on another owner's project: not on the board" '[ $rc != 0 ] && echo "$out" | grep -q "not on the board" && ! grep -q "^edit" "$T/calls"'

: > "$T/calls"
out=$(FAKE_DIRECT_FAIL=1 $B verify 7 --no-test "QA note" 2>&1); rc=$?
check "F5 direct query fails: falls back to the list, still moves" '[ $rc = 0 ] && grep -qx "graphql items" "$T/calls" && grep -qx "edit I7" "$T/calls"'

out=$(python3 -I -c "import sys; sys.path.insert(0, '$ROOT/tools'); import gh_limit as g; print(g.is_secondary('API rate limit already exceeded for user ID 1.'), g.is_secondary('API rate limit exceeded for user'), g.is_secondary('not found'))")
check "F6 is_secondary: already exceeded and plain exceeded: True; other: False" '[ "$out" = "True True False" ]'

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
