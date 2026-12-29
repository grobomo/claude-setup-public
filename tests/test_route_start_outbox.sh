#!/bin/bash
# shellcheck disable=SC2034  # vars are read in eval'd check strings
# #705: route-start waits while the secretary outbox holds an unsent
# post on the card (the Plan: comment). Fake gh, temp DB, no network.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin"
cat > "$T/bin/gh" <<G
#!/bin/bash
case "\$1 \$2" in
  "api user") echo owner ;;
  "issue view") cat "$T/issue.json" ;;
  *) exit 1 ;;
esac
G
chmod +x "$T/bin/gh"
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' > "$T/board.env"
echo '{"state":"OPEN","title":"t","body":"b","labels":[{"name":"worker-ok"}],"comments":[]}' > "$T/issue.json"
export GH=$T/bin/gh BOARD_CONFIG=$T/board.env BOARD_CMD="" \
  ROUTE_PROMPT_ONLY=1 ROUTE_OUT=$T/ro ROUTE_OWNER=owner STATE_DIR=$T/st
DB=$T/s.db
rs() { SECRETARY_DB=$DB python3 -I "$ROOT/tools/route-start" claude2 7 2>&1; }
# row ISSUE REPO SENT AGE_S [BODY]: REPO/SENT "NULL" = empty; creates the table
row() { python3 -I -c "
import sqlite3,sys,time
i,r,s,a=sys.argv[2:6]
c=sqlite3.connect(sys.argv[1])
c.execute('CREATE TABLE IF NOT EXISTS outbox(id INTEGER PRIMARY KEY, item INTEGER, issue INTEGER, body TEXT, created TEXT, tries INTEGER DEFAULT 0, last_error TEXT, sent_at TEXT, repo TEXT)')
t=time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime(time.time()-int(a)))
c.execute('INSERT INTO outbox(issue,body,created,repo,sent_at) VALUES(?,?,?,?,?)',(int(i),(sys.argv[6:7] or ['Plan: x'])[0],t,None if r=='NULL' else r,None if s=='NULL' else s))
c.commit()" "$DB" "$@"; }

rm -f "$DB"; row 7 o/r NULL 60
out=$(rs); rc=$?
check "O1 unsent post on the card: no start, rc 4" '[ $rc = 4 ] && echo "$out" | grep -q "waiting: outbox has a post for #7"'
rm -f "$DB"; row 7 o/r 2026-12-15T00:00:00Z 60
out=$(rs); rc=$?
check "O2 sent post: starts" '[ $rc = 0 ] && echo "$out" | grep -q "DATA-"'
rm -f "$DB"; row 8 o/r NULL 60
out=$(rs); rc=$?
check "O3 unsent post on another issue: starts" '[ $rc = 0 ]'
rm -f "$DB"; row 7 x/y NULL 60
out=$(rs); rc=$?
check "O4 unsent post on another repo: starts" '[ $rc = 0 ]'
rm -f "$DB"; row 7 NULL NULL 60
out=$(rs); rc=$?
check "O5 unsent post, no repo (default repo): no start" '[ $rc = 4 ]'
rm -f "$DB"; row 7 o/r NULL 7200
out=$(rs); rc=$?
check "O6 stuck post older than 30 min: starts" '[ $rc = 0 ]'
rm -f "$DB"; row 7 o/r NULL 60 "[L4 router] note: y"
out=$(rs); rc=$?
check "O9 normal start, only an unsent [L4 router] row: waits, rc 4" '[ $rc = 4 ]'
rm -f "$DB"
out=$(rs); rc=$?
check "O7 missing DB: starts, logged" '[ $rc = 0 ] && echo "$out" | grep -q "no secretary DB"'
echo garbage > "$DB"
out=$(rs); rc=$?
check "O8 unreadable DB: starts, logged" '[ $rc = 0 ] && echo "$out" | grep -q "unreadable"'
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
