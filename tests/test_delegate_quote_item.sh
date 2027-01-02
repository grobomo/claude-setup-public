#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test (#5198, part of #1728): delegate --priority user --quote-item ID
# accepts a GitHub ask stored as a secretary item.
# Run: bash tests/test_delegate_quote_item.sh
cd "$(dirname "$0")/.." || exit 1
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
export STATE_DIR=$D/s; mkdir -p "$STATE_DIR"
export SECRETARY_DB=$D/sec.db
python3 -I - "$SECRETARY_DB" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, gh_key TEXT, kind TEXT, body TEXT, note TEXT)")
rows = [(1, "comment", "Please make the delegate tool take my GitHub asks first, not last", None),
        (2, "comment", "[L4 claude] I will make the delegate tool take GitHub asks first", None),
        (3, "comment", "Please make the delegate tool take my GitHub asks first, not last", "status note: auto-closed (#3940)"),
        (4, "reminder", "Please make the delegate tool take my GitHub asks first, not last", None)]
for r in rows:
    c.execute("INSERT INTO items(id,gh_key,kind,body,note) VALUES(?,?,?,?,?)", (r[0], "k%d" % r[0], r[1], r[2], r[3]))
c.commit()
PY
fail=0
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
rows() { cat "$STATE_DIR/delegate.jsonl" 2>/dev/null | wc -l; }
SPEC="Plan: do it. Step 1: write it. Files: a.py. Done when: the test passes."
run() { id=$1; q=$2; tools/delegate --priority user --quote-item "$id" "$SPEC Asked: \"$q\"" >/dev/null 2>"$D/e"; }
run 1 "take my GitHub asks first, not last"
t "user item quote passes" [ $? = 0 ]
t "row has priority user" grep -q '"priority": "user"' "$STATE_DIR/delegate.jsonl"
n=$(rows)
run 2 "take GitHub asks first"
t "L4 post fails" [ $? = 2 ]
run 1 "take my GitHub asks before all the others"
t "reworded quote fails" [ $? = 2 ]
run 3 "take my GitHub asks first, not last"
t "status note fails" [ $? = 2 ]
run 4 "take my GitHub asks first, not last"
t "non-post kind fails" [ $? = 2 ]
run 99 "take my GitHub asks first, not last"
t "unknown item fails" [ $? = 2 ]
t "no row added by failures" [ "$(rows)" = "$n" ]
exit $fail
