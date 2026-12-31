#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests limit-manager-item-reads.py (#4574). Hermetic: temp state + db.
H="$(cd "$(dirname "$0")/.." && pwd)/modules/claude/continuous-work/limit-manager-item-reads.py"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T CLAUDE_AGENT=manager SECRETARY_DB=$T/s.db
python3 -I - <<PY
import sqlite3
c=sqlite3.connect("$T/s.db")
c.execute("create table items(id integer primary key,status text)")
c.execute("insert into items values(7,'given')"); c.commit()
PY
fail=0
run() { # JSON -> exit code
  printf '%s' "$1" | python3 -I "$H" 2>/dev/null; echo $?; }
chk() { [ "$2" = "$3" ] || { echo "FAIL $1: got $2 want $3"; fail=1; }; }
RD='{"tool_name":"Read","tool_input":{"file_path":"/x/tools/foo"}}'
LS='{"tool_name":"Bash","tool_input":{"command":"ls /tmp"}}'
DL='{"tool_name":"Bash","tool_input":{"command":"tools/delegate JOB"}}'
PD='{"tool_name":"Bash","tool_input":{"command":"gh pr diff 5"}}'
JC='{"tool_name":"Bash","tool_input":{"command":"journalctl -u x"}}'
for _ in 1 2 3 4 5 6 7 8; do run "$LS" >/dev/null; done
chk "call 9 read denied" "$(run "$RD")" 2
chk "gh pr diff allowed" "$(run "$PD")" 0
chk "journalctl denied" "$(run "$JC")" 2
chk "non-read allowed" "$(run "$LS")" 0
chk "delegate allowed" "$(run "$DL")" 0
chk "read after delegate" "$(run "$RD")" 0
for _ in 1 2 3 4 5 6 7 8; do run "$LS" >/dev/null; done
chk "denied again after 8" "$(run "$RD")" 2
export CLAUDE_AGENT=claude2
chk "worker never denied" "$(run "$RD")" 0
export CLAUDE_AGENT=manager
python3 -I -c "import sqlite3;c=sqlite3.connect('$T/s.db');c.execute(\"update items set status='done'\");c.commit()"
chk "no item given: allowed" "$(run "$RD")" 0
[ $fail = 0 ] && echo "ok: all passed"; exit $fail
