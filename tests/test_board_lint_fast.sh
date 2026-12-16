#!/usr/bin/env bash
# Tests #853: `board lint` on a fake board of 300 cards finishes fast with a
# bounded gh call count (shared cards copy, one read; not per card). Fake gh.
# Usage: bash tests/test_board_lint_fast.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/state GH=$T/gh BOARD_CONFIG=$T/board.env
export BOARD_SEEN=$T/seen.json BOARD_SNAPSHOT=$T/snap
export SECRETARY_DB=$T/none.db STATE_DIR=$T/sd
mkdir -p "$T/sd"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' > "$T/board.env"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $(echo "$out" | head -3)"; fail=$((fail+1)); fi; }
# Fake gh: a shell wrapper (cheap to start), python only for the board page
cat > "$T/gh" <<'STUB'
#!/usr/bin/env bash
T=$(dirname "$0")
echo x >> "$T/calls"  # append: safe with parallel calls
if [ "$1 $2" = "api graphql" ]; then exec python3 "$T/page.py" "$@"; fi
exit 0  # comments, issue body: empty, so nobody asked anything
STUB
cat > "$T/page.py" <<'STUB'
import json, random, sys
a = sys.argv[1:]
def card(n):
    st = ["Queued", "Now", "Verify", "Done", "Waiting on user"][n % 5]
    r = random.Random(n)  # distinct titles, like a real board
    title = " ".join("".join(r.choice("abcdefghijklmnopqrstuvwxyz") for _ in range(r.randint(3, 9)))
                     for _ in range(r.randint(4, 9)))
    return {"id": "I%d" % n, "updatedAt": "2026-12-16T00:00:00Z", "fieldValueByName": {"name": st},
            "agent": None,
            "content": {"number": n, "title": title, "state": "CLOSED" if st == "Done" else "OPEN",
                        "updatedAt": "2026-12-16T00:00:00Z",
                        "labels": {"nodes": []}, "issueFieldValues": {"nodes": []}}}
q = a[a.index("-f") + 1]
if 'field(name:"Status")' in q:
    p = {"id": "P", "field": {"id": "F", "options": [
        {"id": "o%d" % i, "name": n} for i, n in
        enumerate(["Queued", "Now", "Verify", "Done", "Waiting on user"])]}}
else:
    p = {"items": {"pageInfo": {"hasNextPage": False, "endCursor": None},
                   "nodes": [card(n) for n in range(1, 301)]}}
print(json.dumps({"data": {"viewer": {"projectV2": p}}}))
STUB
chmod +x "$T/gh"
B="python3 -I $ROOT/tools/board"
cnt() { wc -l < "$T/calls" 2>/dev/null || echo 0; }

# shellcheck disable=SC2034  # read inside the eval-ed check strings
s=$(date +%s.%N); out=$($B lint 2>&1); rc=$?; e=$(date +%s.%N)
# shellcheck disable=SC2034  # read inside the eval-ed check strings
c1=$(cnt)
check "LF1 300-card lint exits 0 in under 5 s" '[ $rc -eq 0 ] && awk "BEGIN{exit !($e - $s < 5)}"'
# one board read + status field (2 gh) + at most one ask lookup (2 calls) per Waiting card
check "LF2 gh calls bounded: 2 + 3 per Waiting card (60 cards)" '[ "$c1" -le $((2 + 3 * 60)) ]'
# shellcheck disable=SC2034  # read inside the eval-ed check strings
c2=$(cnt); out=$($B lint 2>&1)
check "LF3 second lint: only the 60 ask lookups (2 calls each), no board read" '[ $(( $(cnt) - c2 )) -le 120 ]'
check "LF4 no state mismatch reported on a consistent board" '! echo "$out" | grep -q "open but in"'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
