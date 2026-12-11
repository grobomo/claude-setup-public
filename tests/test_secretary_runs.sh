#!/bin/bash
# Tests for `secretary watch-run` (#180): collect queues an item when
# a watched Actions run leaves "waiting" and when it completes. Fake
# gh: run state comes from $RUN ("status conclusion"), no network.
# shellcheck disable=SC2016
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
p = [x for x in a if x.startswith("repos/")]
if p and "/actions/runs/" in p[0]:
    if not os.path.exists(os.environ["RUN"]):
        sys.exit(1)
    st, co = (open(os.environ["RUN"]).read().split() + [""])[:2]
    print(json.dumps({"status": st, "conclusion": co or None,
                      "html_url": "https://example.com/run"}))
    sys.exit(0)
print("[]")
G
chmod +x "$T/gh"
export GH=$T/gh RUN=$T/run REPO=o/r SECRETARY_DB=$T/s.db BOARD_CMD=
S="python3 -I $ROOT/tools/secretary"
items() { python3 -I -c 'import sqlite3,sys; print("\n".join(r[0] for r in sqlite3.connect(sys.argv[1]).execute("SELECT title FROM items WHERE kind=\"run\" ORDER BY id")))' "$SECRETARY_DB"; }

out=$($S watch-run o/pub 42 '#9' 2>&1)
check "R1 unknown run is refused" '[ $? -ne 0 ] && echo "$out" | grep -q "not found"'
out=$($S watch-run o/pub x '#9' 2>&1)
check "R2 run id must be a number" '[ $? -ne 0 ]'
out=$($S watch-run o/pub 42 9 2>&1)
check "R3 issue must be #N" '[ $? -ne 0 ]'

echo waiting > "$RUN"
out=$($S watch-run o/pub 42 '#9' 2>&1)
check "R4 watch-run records the run" '[ $? -eq 0 ] && echo "$out" | grep -q "watching run 42 (waiting) for o/r#9"'
$S collect >/dev/null 2>&1; out=$(items)
check "R5 still waiting: nothing queued" '[ -z "$out" ]'
echo in_progress > "$RUN"
$S collect >/dev/null 2>&1; out=$(items)
check "R6 approved: one item for the issue" '[ "$out" = "run 42 approved, now in_progress" ]'
$S collect >/dev/null 2>&1; out=$(items)
check "R7 no repeat while it runs" '[ "$(echo "$out" | wc -l)" = 1 ]'
out=$($S next 2>&1)
check "R8 next gives it with issue 9" 'echo "$out" | grep -q "#9" && echo "$out" | grep -q "approved"'
echo "completed success" > "$RUN"
$S collect >/dev/null 2>&1; out=$(items)
check "R9 completed: second item with result" 'echo "$out" | sed -n 2p | grep -qx "run 42 finished: success"'
echo "completed failure" > "$RUN"
$S collect >/dev/null 2>&1; out=$(items)
# shellcheck disable=SC2034 # read by check via eval
d=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT done FROM runs WHERE run_id=42").fetchone()[0])' "$SECRETARY_DB")
check "R10 completed watch ends, no more items" '[ "$(echo "$out" | wc -l)" = 2 ] && [ "$d" = 1 ]'

echo in_progress > "$RUN"
$S watch-run o/pub 43 '#9' >/dev/null 2>&1
$S collect >/dev/null 2>&1; out=$(items)
check "R11 a run never waiting gives no approved item" '! echo "$out" | grep -q "run 43"'
python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("UPDATE runs SET created=\"2000-01-01T00:00:00Z\" WHERE run_id=43"); c.commit()' "$SECRETARY_DB"
$S collect >/dev/null 2>&1
out=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT done FROM runs WHERE run_id=43").fetchone()[0])' "$SECRETARY_DB")
check "R12 watch dropped after 7 days" '[ "$out" = 1 ]'

echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
