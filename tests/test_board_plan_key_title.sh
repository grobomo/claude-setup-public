#!/usr/bin/env bash
# Tests #3472: `board add` with a body line "Why: planner draft KEY" starts the
# title with "KEY: " unless it already does. Fake gh, no network.
# Usage: bash tests/test_board_plan_key_title.sh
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


cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
open(os.environ["CALLS"], "a").write(" ".join(a) + "\n")
if a[:2] == ["issue", "create"]:
    print("https://example.invalid/O/R/issues/99")
elif a[:2] == ["issue", "view"] and "state" in a:
    print("OPEN")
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
out=$($B add Queued "Survey the console" $'Plan text\nWhy: planner draft CR-survey' 2>&1)
check "1 title without the key gets 'CR-survey: ' in front" 'grep -q "^issue create .*--title CR-survey: Survey the console" "$CALLS"'

: > "$CALLS"
out=$($B add Queued "CR-survey: Other thing" $'Why: planner draft CR-survey' 2>&1)
check "2 title already starting with the key stays" 'grep -q "^issue create .*--title CR-survey: Other thing" "$CALLS" && ! grep -q "CR-survey: CR-survey" "$CALLS"'

: > "$CALLS"
out=$($B add Queued "Plain card" $'Just a body\nWhy: because' 2>&1)
check "3 no planner-draft line keeps the title" 'grep -q "^issue create .*--title Plain card" "$CALLS" && ! grep -q "CR-survey" "$CALLS"'

: > "$CALLS"
out=$($B add Queued "Plain card" "Body" --key dl-0123abcd 2>&1)
check "4 --key puts the key in the title and a marker in the body" 'grep -q "^issue create .*--title dl-0123abcd: Plain card" "$CALLS" && grep -q "dl-key: dl-0123abcd" "$CALLS"'

: > "$CALLS"
out=$($B add Queued "dl-0123abcd: Has key" "Body" --key dl-0123abcd 2>&1)
check "5 same key in the title is not doubled" '! grep -q "dl-0123abcd: dl-0123abcd" "$CALLS" && grep -q "^issue create" "$CALLS"'

: > "$CALLS"
out=$($B add Queued "dl-11111111: Other" "Body" --key dl-0123abcd 2>&1)
check "6 a title with another key is refused, no card" '! grep -q "^issue create" "$CALLS" && echo "$out" | grep -q "another\|already has key"'

: > "$CALLS"
out=$($B add Queued "T" "Body" --key bogus 2>&1)
check "7 a malformed key is refused, no card" '! grep -q "^issue create" "$CALLS"'

echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
