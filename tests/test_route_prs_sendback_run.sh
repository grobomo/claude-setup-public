#!/bin/bash
# #3040: a send-back is answered only by a commit from a fix run that
# started after it (PR 2681 timeline). No fixes row: commit-date rule.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RP=${RP:-$D/tools/route-prs}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
printf "REPO=o/r\nPUBLIC_REPO=o/p\n" >"$T/board.env"
cat >"$T/gh" <<'EOF2'
#!/bin/bash
case $1 in
  api) case "$3" in
    */issues/5/comments*) echo '{"login":"me","body":"<!-- manager: changes -->","at":"2026-12-24T15:29:12Z","sha":""}' ;;
    */pulls/5/commits*) echo "{\"d\":\"$COMMIT\",\"m\":false}" ;;
  esac; exit 0 ;;
  pr) ;; *) exit 0 ;;
esac
row='{"number":5,"state":"OPEN","url":"u/5","mergeable":"MERGEABLE","headRefName":"claude3/9-x","headRefOid":"abc","mergedAt":null,"body":"","statusCheckRollup":[]}'
if [ "$2" = view ]; then echo "$row"; else echo "[$row]"; fi
EOF2
chmod +x "$T/gh"
ep() { date -u -d "$1" +%s; }
# setrow LAST [START...]: fixes.last, plus fix_starts rows (#3062)
setrow() { rm -f "$T/r.db"; [ -z "$1" ] && return
  python3 -I -c "
import sqlite3,sys
c=sqlite3.connect('$T/r.db');c.execute('create table fixes(pr text primary key,last int)')
c.execute('insert into fixes values(?,?)',('u/5',$(ep "$1")))
if len(sys.argv)>1:
  c.execute('create table fix_starts(pr text,at int)')
  for a in sys.argv[1:]: c.execute('insert into fix_starts values(?,?)',('u/5',int(a)))
c.commit()" "${@:2}"; }
run() { rm -rf "$T/st"; COMMIT=$2 ROUTE_DB=$T/r.db GH=$T/gh BOARD_CONFIG=$T/board.env \
  STATE_DIR=$T/st ROUTE_OWNER=me ROUTE_PRS_CACHE_TTL=0 "$RP" claude3 9; }
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; exit 1; fi; }
setrow "2026-12-24T15:20:00Z"
o=$(run x 2026-12-24T15:29:32Z)
chk "run before send-back, later commit: still changes" 'echo "$o" | grep -q "\"changes\": true"'
chk "same: sent_back true" 'echo "$o" | grep -q "\"sent_back\": true"'
setrow "2026-12-24T15:30:00Z"
o=$(run x 2026-12-24T15:40:00Z)
chk "run after send-back pushed: changes false" 'echo "$o" | grep -q "\"changes\": false"'
setrow "2026-12-24T15:30:00Z"
o=$(run x 2026-12-24T15:29:32Z)
chk "run after send-back, no push yet: changes" 'echo "$o" | grep -q "\"changes\": true"'
setrow ""
o=$(run x 2026-12-24T15:29:32Z)
chk "no fixes row: commit-date rule, answered" 'echo "$o" | grep -q "\"changes\": false"'
# #3062: send-back 15:29:12; run A 15:30 pushed (15:40); run B 15:50 no push
setrow "2026-12-24T15:50:00Z" "$(ep 2026-12-24T15:30:00Z)" "$(ep 2026-12-24T15:50:00Z)"
o=$(run x 2026-12-24T15:40:00Z)
chk "push run then no-push run: still answered" 'echo "$o" | grep -q "\"changes\": false"'
setrow "2026-12-24T15:50:00Z" "$(ep 2026-12-24T15:50:00Z)"
o=$(run x 2026-12-24T15:40:00Z)
chk "only a no-push run after send-back: still sent back" 'echo "$o" | grep -q "\"changes\": true"'
