#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests #2080: `board add` with a title "(part of #N)" puts "Split from
# #N: PARENT TITLE" first in the card body. Fake gh, no network.
# Usage: bash tests/test_board_split_from_line.sh
# shellcheck disable=SC2016,SC2034
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
B="python3 -I $ROOT/tools/board"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/gl GH=$T/gh BOARD_CONFIG=$T/board.env
export BOARD_SEEN=$T/seen.json BOARD_SNAPSHOT=$T/snap BOARD_CARDS_TTL=0
export SECRETARY_DB=$T/none.db STATE_DIR=$T/sd REFLECT_ENV=$T/none.env LINK_REPO=
export CALLS=$T/calls
mkdir -p "$T/sd"; : > "$T/snap"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
open(os.environ["CALLS"], "a").write(" ".join(a) + "\n")
if a[:2] == ["issue", "create"]:
    print("https://example.invalid/O/R/issues/99")
elif a[:2] == ["issue", "view"] and "title" in a:
    print("Big parent task" if a[2] == "52" else "")
elif a[:2] == ["issue", "view"]:
    print("by-claude")
elif a[:2] == ["project", "item-add"]:
    print(json.dumps({"id": "I99"}))
elif a[:2] == ["api", "graphql"]:
    q = a[a.index("-f") + 1]
    if 'field(name:"Status")' in q:
        print(json.dumps({"data": {"viewer": {"projectV2": {"id": "P1", "field": {"id": "F1", "options": [
            {"name": n, "id": "o" + n[:2]} for n in ("Now", "Queued", "Done", "Verify")]}}}}}))
    else:
        print("{}")
else:
    print("")
STUB
chmod +x "$T/gh"
body_of() { cat "$CALLS"; }

: > "$CALLS"; out=$($B add Queued "Step one (part of #52)" "Plan: do it" 2>&1)
check "1 first body line names parent and its title" 'body_of | grep -q "Split from #52: Big parent task"'
check "2 the Plan text is still in the body" 'body_of | grep -q "Plan: do it"'
: > "$CALLS"; out=$($B add Queued "Step two (part of #52)" "Split from #52: x
Plan: y" 2>&1)
check "3 a body that already has the line is not doubled" '! body_of | grep -q "Split from #52: Big parent"'
: > "$CALLS"; out=$($B add Queued "Step three (part of #53)" "Plan: z" 2>&1)
check "4 unreadable parent title: line has the number only" 'body_of | grep -q "Split from #53"'
: > "$CALLS"; out=$($B add Queued "Plain card" "Plan: p" 2>&1)
check "5 no (part of #N): no Split from line" '! body_of | grep -q "Split from"'
echo "passed $pass failed $fail"; [ "$fail" -eq 0 ]
