#!/bin/bash
# Test for the card.merged master-log line of route-merge-green-prs
# (#2935): Sweep.master_merged writes exactly one cards/card.merged
# line, is silent without master-log, never raises, and both merge
# paths call it right after accept(). Fixture: a temp master log.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
cat >"$T/h.py" <<'PY'
import json, importlib.machinery, importlib.util, sys
sys.path.insert(0, sys.argv[1] + "/tools")
l = importlib.machinery.SourceFileLoader("rm", sys.argv[1] + "/tools/route-merge-green-prs")
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("rm", l))
l.exec_module(m)
s = m.Sweep.__new__(m.Sweep)
s.seen = json.load(open(sys.argv[5])) if len(sys.argv) > 5 else {}
s.master_merged(sys.argv[2], sys.argv[3] or None, sys.argv[4] if len(sys.argv) > 4 else None)
if len(sys.argv) > 5:
    json.dump(s.seen, open(sys.argv[5], "w"))
PY
export MASTER_LOG_DIR="$T/ml" MASTER_LOG_JOURNAL=0 ROUTE_DB="$T/none.db"
run() { python3 -I "$T/h.py" "$D" "$@" >/dev/null 2>&1; }
L="$T/ml/master.jsonl"
run 77 2935
chk "merge: exactly one line" "[ \$(wc -l <'$L') = 1 ]"
chk "line is cards/card.merged level 1" \
  "grep -q '\"part\": *\"cards\"' '$L' && grep -q '\"kind\": *\"card.merged\"' '$L' && grep -q '\"level\": *1' '$L'"
chk "subject is the bare card number 2935 (#2959), msg PR 77 merged" \
  "grep -Eq '\"subject\": *\"2935\"' '$L' && ! grep -q 'card-2935' '$L' && grep -q 'PR 77 merged' '$L'"
run 78 ""
chk "no card in title: subject pr-78" "grep -q 'pr-78' '$L'"
chk "missing master-log: no raise, no line" \
  "MASTER_LOG_CMD=$T/nope run 79 1; [ \$? = 0 ] && ! grep -q 'PR 79' '$L'"
printf '#!/bin/sh\nexit 3\n' >"$T/bad"; chmod +x "$T/bad"
chk "failing master-log: no raise" "MASTER_LOG_CMD=$T/bad python3 -I '$T/h.py' '$D' 80 1"
# master-log merges repeats within 10 min, so count calls of a stub
printf '#!/bin/sh\necho "$@" >>"$STUBLOG"\n' >"$T/stub"; chmod +x "$T/stub"
export STUBLOG="$T/stub.log"
G() { grep -c good.card.merged "$STUBLOG"; }
echo '{}' >"$T/seen.json"
MASTER_LOG_CMD="$T/stub" run 81 3059 abcdef1234567890 "$T/seen.json"
chk "good line: one, level 1, names head sha" \
  "[ \$(G) = 1 ] && grep good.card.merged '$STUBLOG' | grep -q 'cards good.card.merged 1 3059 .*abcdef123456'"
MASTER_LOG_CMD="$T/stub" run 82 3059 abcdef1234567890 "$T/seen.json"
chk "second PR same card: still one good line" "[ \$(G) = 1 ]"
MASTER_LOG_CMD="$T/stub" run 83 "" abc "$T/seen.json"
chk "no card: no good line" "[ \$(G) = 1 ]"
# #3101: good.pr.clean, from a read-only routes.db fixture
C() { grep -c good.pr.clean "$STUBLOG"; }
mkdb() { rm -f "$T/r.db"; python3 -I -c "
import sqlite3,sys
c=sqlite3.connect('$T/r.db')
c.execute('CREATE TABLE fixes(pr TEXT PRIMARY KEY, card INTEGER, n INTEGER, noted INTEGER, last INTEGER, head TEXT)')
c.execute('CREATE TABLE fix_starts(pr TEXT, at INTEGER)')
for q in sys.argv[1:]: c.execute(q)
c.commit()" "$@"; }
export ROUTE_DB="$T/r.db"
mkdb
MASTER_LOG_CMD="$T/stub" run 90 3101 abcdef1234567890
chk "no fixes row: one clean line naming PR and head" \
  "[ \$(C) = 1 ] && grep good.pr.clean '$STUBLOG' | grep -q 'PR 90 .*abcdef123456'"
mkdb "INSERT INTO fixes VALUES('o/r/pull/91',1,2,0,0,'h')"
MASTER_LOG_CMD="$T/stub" run 91 3101 abcdef1234567890
chk "fixes n=2: no clean line" "[ \$(C) = 1 ]"
mkdb "INSERT INTO fixes VALUES('o/r/pull/92',1,0,0,0,'h')"
MASTER_LOG_CMD="$T/stub" run 92 3101 abcdef1234567890
chk "fixes n=0: clean line" "[ \$(C) = 2 ]"
mkdb "INSERT INTO fix_starts VALUES('o/r/pull/93',1)"
MASTER_LOG_CMD="$T/stub" run 93 3101 abcdef1234567890
chk "fix_starts row: no clean line" "[ \$(C) = 2 ]"
rm -f "$T/r.db"
MASTER_LOG_CMD="$T/stub" run 94 3101 abcdef1234567890
chk "no db: no clean line, card.merged still written" \
  "[ \$(C) = 2 ] && grep -q 'card.merged 1 3101 PR 94' '$STUBLOG'"
R="$D/tools/route-merge-green-prs"
chk "both merge paths call it after accept" \
  "[ \$(grep -c 'self.master_merged(' '$R') = 2 ] && [ \$(grep -A3 'self.accept(who, n)' '$R' | grep -c 'master_merged') = 2 ]"
chk "failed-merge branches never call it" \
  "! sed -n '/elif rc == 5:/,/self.seen.pop/p' '$R' | grep -q master_merged"
echo "pass=$P fail=$F"; [ "$F" = 0 ]
