#!/usr/bin/env bash
# Tests for remind-secretary-midturn.py (#580).
# Usage: bash tests/test_remind_secretary_midturn.sh
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
H=${1:-$HERE/remind-secretary-midturn.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/state SECRETARY_DB=$T/s.db REMIND_HEADLESS=0
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
run() { echo '{"tool_name":"Bash"}' | python3 -I "$H"; }
# mk STATUS CREATED_MIN_AGO [DUE_MIN_FROM_NOW]: one item in a fresh DB
mk() { python3 - "$SECRETARY_DB" "$1" "$2" "${3:-}" <<'PY'
import sqlite3, sys, datetime as d
db, st, ago, due = sys.argv[1:5]
f = lambda m: (d.datetime.now(d.timezone.utc) + d.timedelta(minutes=m)).strftime("%Y-%m-%dT%H:%M:%SZ")
c = sqlite3.connect(db)
c.execute("CREATE TABLE IF NOT EXISTS items(id INTEGER PRIMARY KEY, title TEXT, created TEXT, due TEXT, status TEXT)")
c.execute("INSERT INTO items(title,created,due,status) VALUES('SECRET TEXT',?,?,?)",
          (f(-int(ago)), f(int(due)) if due else None, st))
c.commit()
PY
}
reset() { rm -f "$SECRETARY_DB"; rm -rf "$STATE_DIR"; }

out=$(run); rc=$?
check "1 no DB: silent, exit 0" '[ $rc -eq 0 ] && [ -z "$out" ]'
mk waiting 41; mk given 5
out=$(run)
check "2 oldest 41 min, 2 open: context with count and age" '[[ "$out" == *"Secretary: 2 item(s) from the user, oldest 41 min (limit 60)"* ]] && [[ "$out" == *additionalContext* ]] && [[ "$out" == *PostToolUse* ]]'
check "3 no item text in the output" '[[ "$out" != *"SECRET TEXT"* ]]'
out=$(run)
check "4 second call at once: throttled (silent)" '[ -z "$out" ]'
touch -d '11 minutes ago' "$STATE_DIR/secretary-midturn-last"
out=$(run)
check "5 reminder file 11 min old: reminds again" '[[ "$out" == *"2 item(s)"* ]]'
touch -d '9 minutes ago' "$STATE_DIR/secretary-midturn-last"
out=$(run)
check "6 reminder file 9 min old: still silent" '[ -z "$out" ]'
reset; mk waiting 29
out=$(run)
check "7 oldest 29 min: below 30, silent" '[ -z "$out" ]'
reset; mk waiting 30
out=$(run)
check "7b oldest exactly 30 min: still silent (older than 30)" '[ -z "$out" ]'
reset; mk "done" 300; mk waiting 90 10
out=$(run)
check "8 done and not-yet-due items do not count" '[ -z "$out" ]'
reset; mk waiting 100 -50
out=$(run)
check "9 a reminder ages from its due time (50 min)" '[[ "$out" == *"oldest 50 min"* ]]'
reset; mk waiting 61
out=$(REMIND_HEADLESS=1 run)
check "10 headless run: silent" '[ -z "$out" ]'
out=$(SECRETARY_REMIND_AFTER_MIN=70 run)
check "11 threshold from env" '[ -z "$out" ]'
reset; echo garbage > "$SECRETARY_DB"
out=$(run); rc=$?
check "12 broken DB: silent, exit 0" '[ $rc -eq 0 ] && [ -z "$out" ]'
out=$(echo 'not json' | python3 -I "$H"); rc=$?
check "13 bad input: silent, exit 0" '[ $rc -eq 0 ] && [ -z "$out" ]'
reset; mk waiting 45
ls "$STATE_DIR" >/dev/null 2>&1; out=$(run)
check "14 read-only: DB file unchanged (no -journal left)" '[ ! -e "$SECRETARY_DB-journal" ]'
echo "passed $pass, failed $fail"; [ "$fail" -eq 0 ]
