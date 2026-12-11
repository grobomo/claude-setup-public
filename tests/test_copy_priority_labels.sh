#!/bin/bash
# Tests for tools/copy-priority-labels-to-field (#134) with a fake gh.
# check() evals its 2nd arg: single quotes are on purpose.
# shellcheck disable=SC2016
cd "$(dirname "$0")/.." || exit 1
S=${S:-tools/copy-priority-labels-to-field}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out"; fail=$((fail+1)); fi; }
echo "PROJECT=1" > "$T/board.env"
# fake gh: queries answer from $T/items.json, mutations are logged
cat > "$T/gh" <<'G'
#!/bin/sh
case "$*" in
  *mutation*) echo "$*" >> "$FAKE/mut"; echo '{"data":{}}' ;;
  *) cat "$FAKE/items.json" ;;
esac
G
chmod +x "$T/gh"
python3 - "$T/items.json" <<'PY'
import json, sys
def iss(n, labels, vals=()):
    return {"content": {"id": f"I{n}", "number": n,
        "repository": {"nameWithOwner": "o/r", "issueFields": {"nodes": [
            {"id": "F1", "name": "Priority", "options": [
                {"id": f"O{i}", "name": f"P{i}"} for i in range(5)]}]}},
        "labels": {"nodes": [{"name": l} for l in labels]},
        "issueFieldValues": {"nodes": list(vals)}}}
items = [iss(1, ["P2"]), iss(2, ["bug"]), iss(3, ["P4", "P1"]),
         iss(4, ["P0"], [{"__typename": "IssueFieldSingleSelectValue",
             "name": "P2", "field": {"name": "Priority"}}]),
         iss(5, [], [{"__typename": "IssueFieldDateValue"}]),
         {"content": {}}]
json.dump({"data": {"viewer": {"projectV2": {"items": {
    "pageInfo": {"hasNextPage": False}, "nodes": items}}}}},
    open(sys.argv[1], "w"))
PY
export FAKE=$T GH=$T/gh BOARD_CONFIG=$T/board.env
out=$(python3 "$S" --dry-run)
check "1 dry run: no mutations" '[ ! -e $T/mut ]'
check "2 P label copied" 'echo "$out" | grep -qx "set  o/r#1 P2"'
check "3 no P label = P3" 'echo "$out" | grep -qx "set  o/r#2 P3"'
check "4 two labels: most urgent" 'echo "$out" | grep -qx "set  o/r#3 P1"'
check "5 field set: kept" 'echo "$out" | grep -qx "keep o/r#4 P2"'
check "6 other field values: skipped" 'echo "$out" | grep -q "^skip o/r#5"'
check "7 drafts ignored, summary" 'echo "$out" | tail -1 | grep -qx "dry run: set 3, kept 1, skipped 1"'
out=$(python3 "$S")
check "8 real run: 3 mutations" '[ "$(wc -l < $T/mut)" = 3 ]'
check "9 mutation has issue+option" 'grep -q "i=I3" $T/mut && grep "i=I3" $T/mut | grep -q "o=O1"'
python3 "$S" --bogus >/dev/null 2>&1
check "10 unknown option: error" '[ $? -ne 0 ]'
echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
