#!/usr/bin/env bash
# Tests #2999: board adopt (run by the manager) adds the manager label
# only to an issue with none of worker-ok, manager or p0-of-N.
# Fake gh (python), no network.
# Usage: bash tests/test_board_adopt_labels.sh
# shellcheck disable=SC2016,SC2034  # vars are read inside eval
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/state GH=$T/gh BOARD_CONFIG=$T/board.env
export BOARD_SEEN=$T/seen.json BOARD_SNAPSHOT=$T/snap BOARD_CARDS_TTL=0
export SECRETARY_DB=$T/none.db STATE_DIR=$T/sd BOARD_QA=$T/qa.tsv
export BOARD_PRIOR=$T/prior.json REFLECT_ENV=$T/none.env LINK_REPO=
export MASTER_LOG_DIR=$T/ml MASTER_LOG_CMD=/nonexistent
export CLAUDE_AGENT=claude FAKE=$T
mkdir -p "$T/sd"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
pass=0; fail=0
out=
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }

cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
T = os.environ["FAKE"]
open(T + "/calls", "a").write(" ".join(a) + "\n")
ST = {"id": "F", "options": [{"id": "o%d" % k, "name": n} for k, n in
      enumerate(["Queued", "Now", "Pending approval", "Verify", "Done"])]}
if a[:2] == ["issue", "view"]:
    print(open(T + "/labels").read().strip()); sys.exit(0)
if a[:2] == ["project", "item-add"]:
    print(json.dumps({"id": "I9"})); sys.exit(0)
if a[:2] == ["project", "item-list"]:
    print(json.dumps({"items": []})); sys.exit(0)
if a[:2] == ["api", "graphql"]:
    q = a[a.index("-f") + 1]
    if "mutation" in q:
        print(json.dumps({"data": {}})); sys.exit(0)
    if "projectItems" in q:
        print(json.dumps({"data": {"viewer": {"login": "Me"}, "repository": {"issue": {
            "number": 9, "title": "t9", "state": "OPEN", "updatedAt": "x",
            "labels": {"nodes": []}, "projectItems": {"nodes": []}}}}}))
        sys.exit(0)
    print(json.dumps({"data": {"viewer": {"projectV2": {"id": "P", "field": ST}}}}))
    sys.exit(0)
sys.exit(0)
STUB
chmod +x "$T/gh"
B="python3 -I $ROOT/tools/board"
run() { out=$("$@" 2>&1); rc=$?; }
labelled() { grep -q -- '--add-label manager' "$T/calls"; }
adopt() { : > "$T/calls"; printf '%s\n' "$1" > "$T/labels"; run $B adopt 9; }

adopt ""
check "A1 no labels: manager label added" '[ $rc = 0 ] && labelled'
adopt "worker-ok"
check "A2 worker-ok: no manager label" '[ $rc = 0 ] && ! labelled'
adopt "p0-of-1728"
check "A3 p0-of-1728: no manager label" '[ $rc = 0 ] && ! labelled'
adopt "bug"
check "A4 other label only: manager label added" '[ $rc = 0 ] && labelled'

echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
