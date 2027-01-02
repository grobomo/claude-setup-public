#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2154  # vars are read inside eval
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests #4890: `board close-step N --evidence FILE PROOF` on a done
# "Manager step from PR N" card: one proof line, -> Verify with a QA row,
# no ok|problem ask. Refuses a missing or empty evidence file, a blank
# proof, and a card that is not a manager step (nothing posted, no move).
# Fake gh (python) and fake secretary, no network.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/state GH=$T/gh BOARD_CONFIG=$T/board.env SECRETARY=$T/sec
export BOARD_SEEN=$T/seen.json BOARD_SNAPSHOT=$T/snap BOARD_CARDS_TTL=0
export SECRETARY_DB=$T/none.db STATE_DIR=$T/sd BOARD_QA=$T/qa.tsv
export BOARD_PRIOR=$T/prior.json REFLECT_ENV=$T/none.env LINK_REPO='' BOARD_QUEUE_REPO=$T/nope
mkdir -p "$T/sd"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys
T = os.path.dirname(os.path.abspath(__file__))
a = sys.argv[1:]
ST = {"id": "F", "options": [{"id": "o%d" % k, "name": n} for k, n in
      enumerate(["Queued", "Now", "Pending approval", "Verify", "Done"])]}
if a[:2] == ["issue", "view"]:
    print(json.dumps({"title": os.environ["FAKE_TITLE"]}))
elif a[:2] == ["api", "graphql"]:
    q = a[a.index("-f") + 1]
    if "mutation" in q:
        print(json.dumps({"data": {}})); sys.exit(0)
    if "projectItems" in q:
        print(json.dumps({"data": {"viewer": {"login": "Me"}, "repository": {"issue": {
            "number": 7, "title": "t7", "state": "OPEN", "updatedAt": "x",
            "labels": {"nodes": []}, "projectItems": {"nodes": [{
                "id": "I7", "updatedAt": "x", "isArchived": False,
                "project": {"id": "P", "number": 1, "owner": {"login": "me"}, "field": ST},
                "fieldValueByName": {"name": "Queued"}, "agent": None}]}}}}}))
        sys.exit(0)
    print(json.dumps({"data": {"viewer": {"projectV2": {"id": "P", "field": ST}}}}))
elif a[:2] == ["project", "item-edit"]:
    open(T + "/calls", "a").write("edit " + a[a.index("--id") + 1] + "\n")
STUB
printf '#!/bin/sh\ncat "$4" >>"%s/say.log"\n' "$T" > "$T/sec"
chmod +x "$T/gh" "$T/sec"
B="python3 -I $ROOT/tools/board"
echo "step output" > "$T/ev.txt"; : > "$T/empty.txt"
run() { : > "$T/calls"; : > "$BOARD_QA"; rm -f "$T/say.log"; out=$($B close-step 7 "$@" 2>&1); rc=$?; }
moved() { grep -qx "edit I7" "$T/calls"; }
export FAKE_TITLE="Manager step from PR 3: thing"

run --evidence "$T/ev.txt" "ran the step"
check "C1 good evidence: one proof line with hash" '[ $rc = 0 ] && [ "$(wc -l < "$T/say.log")" = 1 ] && grep -q "Manager step done: ran the step" "$T/say.log" && grep -q "sha256" "$T/say.log"'
check "C2 moved to Verify, QA row, no ask" 'moved && grep -q "^7	" "$BOARD_QA" && ! grep -q "ok|problem" "$T/say.log"'
run --evidence "$T/none.txt" "ran"
check "C3 missing evidence: rc 2, nothing posted or moved" '[ $rc = 2 ] && [ ! -e "$T/say.log" ] && ! moved'
run --evidence "$T/empty.txt" "ran"
check "C4 empty evidence: rc 2, nothing posted or moved" '[ $rc = 2 ] && [ ! -e "$T/say.log" ] && ! moved'
run --evidence "$T/ev.txt" "   "
check "C5 blank proof: rc 2" '[ $rc = 2 ] && [ ! -e "$T/say.log" ] && ! moved'
FAKE_TITLE="#7 Some other card" run --evidence "$T/ev.txt" "ran"
check "C6 not a manager-step card: rc 2, nothing posted or moved" '[ $rc = 2 ] && [ ! -e "$T/say.log" ] && ! moved'
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
