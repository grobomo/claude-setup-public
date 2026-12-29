#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2154  # checks are eval strings
# #4117 (RCA 0043 fix A): an approved PR with a conflict and its
# rebases used up waits on the manager; the sweep must not say
# "its worker rebases it". An approved mergeable PR still merges.
# shellcheck source=tests/lib/merge-green-setup.sh
. "$(dirname "$0")/lib/hermetic-header.sh"
. "$(dirname "$0")/lib/merge-green-setup.sh"
export SWEEP_NO_RECHECK_S=0 ROUTE_DB=$T/routes.db
HB=$T/hb.json; export ROUTE_HEARTBEAT=$HB
echo '{"routes":[{"card":324}]}' >"$HB"
# db N: rebases n=N for PR 12 (no fixes row: noted=0, as PR 3555)
db() {
  rm -f "$ROUTE_DB"
  python3 -I - "$ROUTE_DB" "$1" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("CREATE TABLE fixes(pr TEXT PRIMARY KEY, n INTEGER,"
          " noted INTEGER, last REAL, head TEXT, cap_head TEXT)")
c.execute("CREATE TABLE rebases(pr TEXT PRIMARY KEY, n INTEGER)")
c.execute("INSERT INTO rebases VALUES('https://github.com/o/p/pull/12',?)",
          (int(sys.argv[2]),))
c.commit()
PY
}
dirty() { pr ''; sed -i 's/"MERGEABLE"/"CONFLICTING"/; s/"CLEAN"/"DIRTY"/' "$T/list.json"; }
W='waits on the manager'; R='its worker rebases it'
reset; db 3; dirty; touch "$T/rv/pr-12-${H:0:12}.ok"; go
t "a: approved, conflict, rebases 3/3: waits" 'grep -q "$W" <<<"$out"'
t "a: no false 'worker rebases it'" '! grep -q "$R" <<<"$out"'
t "a: not merged" '! merged'
reset; db 2; dirty; touch "$T/rv/pr-12-${H:0:12}.ok"; go
t "rebases 2/3: worker still rebases" 'grep -q "$R" <<<"$out" && ! grep -q "$W" <<<"$out"'
reset; db 3; dirty; go
t "no OK at head: worker path" 'grep -q "$R" <<<"$out" && ! grep -q "$W" <<<"$out"'
reset; db 3; pr ''; touch "$T/rv/pr-12-${H:0:12}.ok"; go
t "b: approved, mergeable: not capped, merges" '! grep -q "$W" <<<"$out" && merged'
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
