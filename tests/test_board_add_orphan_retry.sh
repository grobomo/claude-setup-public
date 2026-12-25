#!/usr/bin/env bash
# Tests #2999: board add retries a failed item-add once; if it fails
# again it prints "board: #N made but not on the board", exits 3 and
# writes no card.opened line. Fake gh (python), no network.
# Usage: bash tests/test_board_add_orphan_retry.sh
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
export CLAUDE_AGENT=claude2 FAKE=$T
J=$T/ml/master.jsonl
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
open(T + "/calls", "a").write(" ".join(a[:2]) + "\n")
ST = {"id": "F", "options": [{"id": "o%d" % k, "name": n} for k, n in
      enumerate(["Queued", "Now", "Pending approval", "Verify", "Done"])]}
if a[:2] == ["issue", "create"]:
    print("https://github.com/O/R/issues/42"); sys.exit(0)
if a[:2] == ["project", "item-add"]:
    left = int(open(T + "/fails").read())
    if left > 0:
        open(T + "/fails", "w").write(str(left - 1))
        print("HTTP 502", file=sys.stderr); sys.exit(1)
    print(json.dumps({"id": "I42"})); sys.exit(0)
if a[:2] == ["api", "graphql"]:
    q = a[a.index("-f") + 1]
    if "mutation" in q:
        print(json.dumps({"data": {}})); sys.exit(0)
    print(json.dumps({"data": {"viewer": {"projectV2": {"id": "P", "field": ST}}}}))
    sys.exit(0)
sys.exit(0)
STUB
chmod +x "$T/gh"
B="python3 -I $ROOT/tools/board"
run() { out=$("$@" 2>&1); rc=$?; }
adds() { grep -c '^project item-add' "$T/calls"; }

: > "$T/calls"; echo 1 > "$T/fails"
run $B add Queued "a card"
check "R1 item-add fails once: rc 0, one card" '[ $rc = 0 ] && [ "$(adds)" = 2 ] && grep -q "#42 a card" <<<"$out"'
check "R2 one card.opened line" '[ "$(grep -c card.opened "$J")" = 1 ]'

rm -rf "$T/ml"; : > "$T/calls"; echo 2 > "$T/fails"
run $B add Queued "a card"
check "R3 fails twice: rc 3, names the orphan" '[ $rc = 3 ] && grep -qx "board: #42 made but not on the board" <<<"$out"'
check "R4 tried exactly twice" '[ "$(adds)" = 2 ]'
check "R5 no card.opened line" '! grep -qs card.opened "$J"'

echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
