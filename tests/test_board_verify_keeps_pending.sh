#!/usr/bin/env bash
# Tests #2698: `board verify N` keeps a card in Pending approval when
# wiki/queue/N.steps is on origin/main (no move, no QA row); no steps
# file, another column, or an unreadable origin/main -> Verify as before.
# Fake gh (python) and a throwaway git repo, no network.
# Usage: bash tests/test_board_verify_keeps_pending.sh
# shellcheck disable=SC2016,SC2034  # vars are read inside eval
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/state GH=$T/gh BOARD_CONFIG=$T/board.env
export BOARD_SEEN=$T/seen.json BOARD_SNAPSHOT=$T/snap BOARD_CARDS_TTL=0
export SECRETARY_DB=$T/none.db STATE_DIR=$T/sd BOARD_QA=$T/qa.tsv
export BOARD_PRIOR=$T/prior.json REFLECT_ENV=$T/none.env LINK_REPO=
mkdir -p "$T/sd"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }

# Fake gh: card 7 in the column $FAKE_COL. Logs "edit ID" per move.
cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys
T = os.path.dirname(os.path.abspath(__file__))
a = sys.argv[1:]
col = os.environ.get("FAKE_COL", "Queued")
ST = {"id": "F", "options": [{"id": "o%d" % k, "name": n} for k, n in
      enumerate(["Queued", "Now", "Pending approval", "Verify", "Done"])]}
if a[:2] == ["api", "graphql"]:
    q = a[a.index("-f") + 1]
    if "mutation" in q:
        print(json.dumps({"data": {}})); sys.exit(0)
    if "projectItems" in q:
        print(json.dumps({"data": {"viewer": {"login": "Me"}, "repository": {"issue": {
            "number": 7, "title": "t7", "state": "OPEN", "updatedAt": "x",
            "labels": {"nodes": []}, "projectItems": {"nodes": [{
                "id": "I7", "updatedAt": "x", "isArchived": False,
                "project": {"id": "P", "number": 1, "owner": {"login": "me"}, "field": ST},
                "fieldValueByName": {"name": col}, "agent": None}]}}}}}))
        sys.exit(0)
    print(json.dumps({"data": {"viewer": {"projectV2": {"id": "P", "field": ST}}}}))
elif a[:2] == ["project", "item-edit"]:
    open(T + "/calls", "a").write("edit " + a[a.index("--id") + 1] + "\n")
STUB
chmod +x "$T/gh"
B="python3 -I $ROOT/tools/board"

# Queue repo: origin/main has wiki/queue/7.steps.
Q=$T/q; git init -q --bare "$T/o.git"; git init -q -b main "$Q"
qg() { git -C "$Q" -c user.name=t -c user.email=t@x "$@"; }
mkdir -p "$Q/wiki/queue"; printf '# x\n/bin/true\n' > "$Q/wiki/queue/7.steps"
qg remote add origin "$T/o.git"; qg add -A; qg commit -qm s
qg push -q origin HEAD:main; qg fetch -q
export BOARD_QUEUE_REPO=$Q
run() { : > "$T/calls"; : > "$BOARD_QA"; out=$($B verify 7 --no-test t 2>&1); rc=$?; }
moved() { grep -qx "edit I7" "$T/calls"; }
qa() { grep -q "^7	" "$BOARD_QA"; }

FAKE_COL="Pending approval" run
check "K1 steps on main + Pending approval: stays, no QA row" '[ $rc = 0 ] && ! moved && ! qa && [[ "$out" == "#7 stays in Pending approval: wiki/queue/7.steps on main" ]]'

FAKE_COL=Queued run
check "K2 steps on main + Queued: -> Verify, QA row" '[ $rc = 0 ] && moved && qa && [[ "$out" == "#7 -> Verify"* ]]'

qg rm -q wiki/queue/7.steps; qg commit -qm r; qg push -q origin HEAD:main; qg fetch -q
FAKE_COL="Pending approval" run
check "K3 no steps file + Pending approval: -> Verify" '[ $rc = 0 ] && moved && qa && [[ "$out" == "#7 -> Verify"* ]]'

BOARD_QUEUE_REPO=$T/nope FAKE_COL="Pending approval" run
check "K4 lookup fails: -> Verify plus one stderr line" '[ $rc = 0 ] && moved && qa && [ "$(grep -c "cannot read wiki/queue/7.steps" <<<"$out")" = 1 ]'

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
