#!/usr/bin/env bash
# Tests #1208: `board add` with a title ending "(from #N)" takes worker-ok
# off the parent #N (the sub-card owns the work). Fake gh, no network.
# #2310: a "(part of #N)" card gets N's p0-of-M label; lint names one without.
# Usage: bash tests/test_board_add_from_parent.sh
# shellcheck disable=SC2016,SC2034  # checks are eval'd strings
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

# Fake gh: card 50 carries worker-ok, card 51 does not; every call is logged.
cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
open(os.environ["CALLS"], "a").write(" ".join(a) + "\n")
if a[:2] == ["issue", "create"]:
    print("https://example.invalid/O/R/issues/99")
elif a[:2] == ["issue", "view"] and "state" in a:
    print("CLOSED" if a[2] in ("55", "57") else "OPEN")
elif a[:2] == ["issue", "view"]:
    if a[2] == "56":
        print("p0-of-57\nby-claude")
    elif a[2] == "55":
        print("p0-of-55\nby-claude")
    elif a[2] == "54":
        print("p0-of-54\nby-claude")
    else:
        print("worker-ok\nby-claude" if a[2] in ("50", "52", "53") else "by-claude")
elif a[:2] == ["pr", "list"]:
    print(json.dumps([{"number": 7, "title": "#50 Rework thing"},
                      {"number": 8, "title": "#501 other"},
                      {"number": 9, "title": "x (part of #52)"}]))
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

: > "$CALLS"
out=$($B add Queued "Child work (from #53)" 2>&1)
check "1 child of a worker-ok parent: label removed from #53" 'grep -q "^issue edit 53 .*--remove-label worker-ok" "$CALLS"'
check "2 child add prints the removal line" 'echo "$out" | grep -qxF "parent #53: worker-ok removed (sub-card owns the work)"'

: > "$CALLS"
out=$($B add Queued "Child work (from #51)" 2>&1)
check "3 parent without worker-ok: no edit" '! grep -q "^issue edit" "$CALLS" && ! echo "$out" | grep -q "removed"'

: > "$CALLS"
out=$($B add Queued "Plain card" 2>&1)
check "4 no (from #N): no issue view or edit" '! grep -q "^issue view" "$CALLS" && ! grep -q "^issue edit" "$CALLS"'

: > "$CALLS"
out=$($B add Queued "Mentions (from #50) in the middle" 2>&1)
check "5 (from #N) not at the end: ignored" '! grep -q "^issue edit" "$CALLS"'


: > "$CALLS"
out=$($B add Queued "Child work (from #50)" 2>&1)
check "6 parent with open PR: kept, no edit" '! grep -q "^issue edit" "$CALLS" && echo "$out" | grep -qxF "parent #50 kept: open PR 7"'

: > "$CALLS"
out=$($B add Queued "Part (part of #52)" 2>&1)
check "7 part of #52 with a (part of) PR: kept" '! grep -q "^issue edit" "$CALLS" && echo "$out" | grep -qF "parent #52 kept: open PR 9"'

: > "$CALLS"
out=$($B add Queued "Part (part of #53)" 2>&1)
check "8 part of #53 no PR: removed" 'grep -q "^issue edit 53 .*--remove-label worker-ok" "$CALLS"'

: > "$CALLS"
out=$($B add Queued "Phase (part of #54)" 2>&1)
check "9 part of a p0-of-54 parent: label copied" 'grep -q "^issue create .*--label p0-of-54" "$CALLS"'

# #4962: "(part of #N;" and "(part of #N," count too
: > "$CALLS"
out=$($B add Queued "Phase (part of #54; more)" 2>&1)
check "9b (part of #54; ...): label copied" 'grep -q "^issue create .*--label p0-of-54" "$CALLS"'
: > "$CALLS"
out=$($B add Queued "Phase (part of #54, more)" 2>&1)
check "9c (part of #54, ...): label copied" 'grep -q "^issue create .*--label p0-of-54" "$CALLS"'

: > "$CALLS"
out=$($B add Queued "Phase (part of #54)" "" --label p0-of-9 2>&1)
check "10 caller's p0-of label kept, parent's not added" '! grep -q "p0-of-54" "$CALLS" && grep -q "^issue create .*--label p0-of-9" "$CALLS"'

: > "$CALLS"
out=$($B add Queued "Phase (part of #51)" 2>&1)
check "11 parent without p0-of: no p0 label" '! grep -q "^issue create .*p0-of" "$CALLS"'

: > "$CALLS"
out=$($B add Queued "Phase (part of #55)" 2>&1)
check "13 parent p0-of-55 but 55 closed: no label copied" '! grep -q "^issue create .*p0-of" "$CALLS"'
: > "$CALLS"
out=$($B add Queued "Phase (part of #56)" 2>&1)
check "14 parent p0-of-57, 57 closed: not copied" '! grep -q "^issue create .*p0-of" "$CALLS"'

out=$(python3 -I - "$ROOT/tools/board" <<'PY'
import importlib.machinery, sys
b = importlib.machinery.SourceFileLoader("board", sys.argv[1]).load_module()
def c(n, t, l, st="OPEN", col="Queued"):
    return {"content": {"number": n}, "title": t, "labels": l, "state": st, "status": col}
for line in b.p0_label_gaps([c(54, "Parent", ["p0-of-54"]),
        c(60, "A (part of #54)", []), c(61, "B (part of #54)", ["p0-of-54"]),
        c(62, "C (part of #54)", [], "CLOSED", "Done"), c(63, "D (part of #51)", []),
        c(51, "Other", []),
        c(70, "Closed P0", ["p0-of-70"], "CLOSED", "Done"),
        c(71, "E (part of #70)", []),
        c(72, "Off-board P0 child", ["p0-of-57"]),
        c(73, "F (part of #72)", [])], "O/R"):
    print(line)
PY
)
check "12 lint names #60 only (closed P0 #70 and #57 silent)" '[ "$out" = "#60 is part of #54 but lacks p0-of-54: gh issue edit 60 -R O/R --add-label p0-of-54" ]'

echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
