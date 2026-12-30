#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2154  # checks are eval strings
# #4339: a manager send-back still queued in the secretary outbox
# (relay stopped) holds the merge of a green PR (RCA 0098).
# shellcheck source=lib/merge-green-setup.sh
. "$(dirname "$0")/lib/merge-green-setup.sh"
export SWEEP_NO_RECHECK_S=0
M='<!-- manager: changes -->'
export SECRETARY_DB=$T/sec.db
q() {  # q BODY CREATED [SENT_AT]: one outbox row for PR 12
  rm -f "$SECRETARY_DB"
  python3 -I -c '
import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
c.execute("CREATE TABLE outbox(id INTEGER PRIMARY KEY,item INTEGER,issue INTEGER,body TEXT,created TEXT,tries INTEGER DEFAULT 0,last_error TEXT,sent_at TEXT,repo TEXT)")
c.execute("INSERT INTO outbox(issue,body,created,repo,sent_at) VALUES(12,?,?,?,?)",(sys.argv[2],sys.argv[3],"o/p",sys.argv[4] or None))
c.commit()' "$SECRETARY_DB" "$1" "$2" "${3:-}"
}
commit() { echo '{"title":"#324 x","state":"open","draft":false,"head":{"ref":"claude3/324-x","sha":"'"$H"'"},"commits":[{"oid":"'"$H"'","committedDate":"'"$1"'"}]}' >"$T/view.json"; }
reset; q $'[L4 claude] Review: changes\n'"$M" 2030-01-01T00:00:00Z; go
t "queued send-back: not merged" '! merged'
t "queued send-back: logged" 'grep -q "queued in the secretary outbox" <<<"$out"'
reset; q $'ok\nfine' 2030-01-01T00:00:00Z; go
t "queued non-marker row: merged" 'merged'
reset; q "x
$M" 2030-01-01T00:00:00Z 2030-01-01T00:01:00Z; go
t "already sent row: merged (route-prs reads it)" 'merged'
reset; rm -f "$SECRETARY_DB"; go
t "no db: merged" 'merged'
reset; q "x
$M" 2030-01-01T00:00:00Z; commit 2031-01-01T00:00:00Z; go
t "push after the queued row: merged" 'merged'
reset; q "x
$M" 2030-01-01T00:00:00Z; commit 2029-01-01T00:00:00Z; go
t "row newer than the head commit: held" '! merged'
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
