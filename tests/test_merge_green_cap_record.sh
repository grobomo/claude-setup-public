#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2154  # checks are eval strings
# #4767: the sweep line for a capped conflicting PR names the open
# record (planner entry or secretary item) or says there is none;
# before, it claimed one from fixes.noted alone (PR 3603, 296 lines).
# shellcheck source=tests/lib/merge-green-setup.sh
. "$(dirname "$0")/lib/hermetic-header.sh"
. "$(dirname "$0")/lib/merge-green-setup.sh"
export SWEEP_NO_RECHECK_S=0 ROUTE_DB=$T/routes.db
export SECRETARY_DB=$T/sec.db PLANNER_BACKLOG=$T/backlog.md
HB=$T/hb.json; export ROUTE_HEARTBEAT=$HB
echo '{"routes":[{"card":324}]}' >"$HB"
python3 -I - "$ROUTE_DB" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("CREATE TABLE fixes(pr TEXT PRIMARY KEY, n INTEGER,"
          " noted INTEGER, last REAL, head TEXT, cap_head TEXT)")
c.execute("INSERT INTO fixes VALUES('https://github.com/o/p/pull/12',"
          "2,1,0,'x','x')")
c.commit()
PY
# sec CLOSED: one cap item for PR 12, closed when CLOSED=1
sec() {
  rm -f "$SECRETARY_DB"
  python3 -I - "$SECRETARY_DB" "$1" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, title TEXT,"
          " status TEXT, closed_at TEXT)")
c.execute("INSERT INTO items VALUES(41,'#324 PR 12: fix cap hit, needs"
          " a hand',?,?)", ("done", "t") if sys.argv[2] == "1"
          else ("waiting", None))
c.commit()
PY
}
dirty() { pr ''; sed -i 's/"MERGEABLE"/"CONFLICTING"/; s/"CLEAN"/"DIRTY"/' "$T/list.json"; }
L='fix cap hit and rebases used, no more runs'
reset; sec 1; rm -f "$PLANNER_BACKLOG"; dirty; go
t "closed item, no entry: says none" 'grep "$L" <<<"$out" | grep -q "no open item or planner entry found"'
t "no false item claim" '! grep -q "secretary item\|a planner card has it" <<<"$out"'
reset; sec 0; dirty; go
t "open item: names it" 'grep "$L" <<<"$out" | grep -q "secretary item 41"'
reset; sec 1; printf '\n## late-rebase-pr12-abcdef12\n- title: x\n' >"$PLANNER_BACKLOG"; dirty; go
t "planner entry: names it" 'grep "$L" <<<"$out" | grep -q "planner entry late-rebase-pr12-abcdef12"'
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
