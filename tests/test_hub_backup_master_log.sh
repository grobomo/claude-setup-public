#!/bin/bash
# hub backup.py -> master-log: hub.backup.done / hub.backup.failed (#2970).
# shellcheck disable=SC2034  # J, RC are read inside eval strings
# B=path overrides the script (mutation checks).
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
B=${B:-$R/modules/hub/backup.py}
T=$(mktemp -d /tmp/hub-backup-ml-XXXXXX)
trap 'rm -rf "$T"' EXIT
export MASTER_LOG_DIR=$T/ml MASTER_LOG_CMD=$R/tools/master-log MASTER_LOG_JOURNAL=0
J=$MASTER_LOG_DIR/master.jsonl
F=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; F=1; fi; }
python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute("create table event(id integer primary key)")
c.execute("insert into event default values"); c.commit()' "$T/hub.db"
python3 -I "$B" backup "$T/hub.db" "$T/good.db" >/dev/null 2>&1; RC=$?
chk "1 good backup rc 0" '[ $RC = 0 ]'
chk "2 one done line: part hub, level 1, subject = file name" \
  '[ "$(wc -l <"$J")" = 1 ] && grep -q "hub.backup.done" "$J" && grep -q "\"part\": *\"hub\"" "$J" && grep -q "\"level\": *1" "$J" && grep -q "\"subject\": *\"good.db\"" "$J" && ! grep -q "$T" "$J"'
python3 -I "$B" backup "$T/missing.db" "$T/bad.db" >/dev/null 2>&1; RC=$?
chk "3 failed backup rc 1" '[ $RC = 1 ]'
chk "4 one failed line, level 2" \
  '[ "$(grep -c hub.backup.failed "$J")" = 1 ] && grep hub.backup.failed "$J" | grep -q "\"level\": *2" && grep hub.backup.failed "$J" | grep -q "no such database"'
chk "5 restore writes no line" \
  'python3 -I "$B" restore "$T/good.db" "$T/r.db" >/dev/null 2>&1 && [ "$(wc -l <"$J")" = 2 ]'
MASTER_LOG_CMD=/nonexistent python3 -I "$B" backup "$T/hub.db" "$T/g2.db" >/dev/null 2>&1; RC=$?
chk "6 missing master-log: backup still rc 0, file made" '[ $RC = 0 ] && [ -f "$T/g2.db" ]'
printf '#!/bin/sh\nexit 3\n' >"$T/bad"; chmod +x "$T/bad"
MASTER_LOG_CMD=$T/bad python3 -I "$B" backup "$T/missing.db" "$T/x.db" >/dev/null 2>&1; RC=$?
chk "7 failing master-log: failed backup still rc 1" '[ $RC = 1 ]'
chk "8 rules Filter: failed line gets level 2, done line level 1" \
  'python3 -I -c "import sys,json; sys.path.insert(0,sys.argv[1]+\"/modules/pain\"); import master_log_rules as m; f=m.Filter(raiser=lambda e,l: None); ls=[json.loads(x) for x in open(sys.argv[2])]; g={e[\"kind\"]: f.process(e)[\"level\"] for e in ls}; sys.exit(0 if g.get(\"hub.backup.failed\")==2 and g.get(\"hub.backup.done\")==1 else 1)" "$R" "$J"'
exit $F
