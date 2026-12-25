#!/usr/bin/env bash
# Tests #2902: tools/board writes part=cards master-log lines (card.moved,
# card.blocked), origin=masterlog when BOARD_ORIGIN=masterlog, and a missing
# or failing master-log never changes the board exit code or output.
# Fake gh (python), no network.
# Usage: bash tests/test_board_master_log.sh
# shellcheck disable=SC2016,SC2034  # vars are read inside eval
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/state GH=$T/gh BOARD_CONFIG=$T/board.env
export BOARD_SEEN=$T/seen.json BOARD_SNAPSHOT=$T/snap BOARD_CARDS_TTL=0
export SECRETARY_DB=$T/none.db STATE_DIR=$T/sd BOARD_QA=$T/qa.tsv
export BOARD_PRIOR=$T/prior.json REFLECT_ENV=$T/none.env LINK_REPO=
export MASTER_LOG_DIR=$T/ml MASTER_LOG_CMD=$ROOT/tools/master-log
J=$T/ml/master.jsonl
mkdir -p "$T/sd"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
pass=0; fail=0
out=
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }

cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, sys
a = sys.argv[1:]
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
                "fieldValueByName": {"name": "Queued"}, "agent": None}]}}}}}))
        sys.exit(0)
    print(json.dumps({"data": {"viewer": {"projectV2": {"id": "P", "field": ST}}}}))
STUB
chmod +x "$T/gh"
B="python3 -I $ROOT/tools/board"
run() { out=$("$@" 2>&1); rc=$?; }

run $B move 7 Verify
check "L1 move: rc 0, one jsonl line part=cards card.moved" '[ $rc = 0 ] && [ "$(wc -l <"$J")" = 1 ] && grep -q "\"part\":\"cards\"" "$J" && grep -q "card.moved" "$J" && grep -q "\"subject\":\"#7\"" "$J"'
check "L2 no origin on a plain move" '! grep -q origin=masterlog "$J"'

rm -rf "$T/ml"; BOARD_ORIGIN=masterlog run $B move 7 Verify
check "L3 BOARD_ORIGIN=masterlog marks origin=masterlog" '[ $rc = 0 ] && grep -q origin=masterlog "$J"'

rm -rf "$T/ml"; run $B block 7 "waits on #8"
check "L4 block: card.blocked line" '[ $rc = 0 ] && grep -q card.blocked "$J"'

MASTER_LOG_CMD=/nonexistent run $B move 7 Verify
check "L5 missing master-log: rc 0, output unchanged" '[ $rc = 0 ] && grep -qx "#7 -> Verify" <<<"$out"'
printf '#!/bin/sh\nexit 3\n' > "$T/bad"; chmod +x "$T/bad"
MASTER_LOG_CMD=$T/bad run $B move 7 Verify
check "L6 failing master-log: rc 0, output unchanged" '[ $rc = 0 ] && grep -qx "#7 -> Verify" <<<"$out"'
MASTER_LOG_CMD=$T/bad run $B move 7 Now
check "L7 a refused move still exits non-zero" '[ $rc != 0 ]'

echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
