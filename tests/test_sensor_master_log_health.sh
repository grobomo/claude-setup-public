#!/bin/bash
# #2903: master-log-health sensor: seq gaps and a stuck spool.
# S= overrides the sensor (mutation checks). Fixtures only.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$D/modules/pain/sensors/master-log-health}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1 ($OUT)"; F=$((F+1)); fi; }
printf '#!/bin/bash\necho "$@" >>%s/pain.log\n' "$T" >"$T/pain"
chmod +x "$T/pain"
L=$T/log
fresh() { rm -rf "$L"; mkdir -p "$L"
  for i in 1 2 3; do echo "{\"seq\":$i}"; done >"$L/master.jsonl.1"
  for i in 4 5 6; do echo "{\"seq\":$i}"; done >"$L/master.jsonl"; }
run() { OUT=$(MASTER_LOG_DIR=$L PAIN_CMD=$T/pain "$S" 2>&1); RC=$?; }

fresh; run
chk "clean fixture: exit 0" '[ $RC = 0 ]'
rm -rf "$L"; mkdir -p "$L"; run
chk "empty dir: exit 0" '[ $RC = 0 ]'
fresh; sed -i '2d' "$L/master.jsonl"; run
chk "deleted middle line: exit 1" '[ $RC = 1 ]'
chk "deleted line: says gap" 'grep -q "seq gap: 6 after 4" <<<"$OUT"'
fresh; sed -i '1d' "$L/master.jsonl"; run
chk "gap across .1 and current: exit 1" '[ $RC = 1 ]'
fresh; echo '{"seq":2}' >>"$L/master.jsonl"; run
chk "seq backwards: exit 1" '[ $RC = 1 ]'
chk "backwards: named" 'grep -q backwards <<<"$OUT"'
fresh; echo '{"seq":9}' >"$L/spool.jsonl"; run
chk "fresh small spool: exit 0" '[ $RC = 0 ]'
touch -d '11 minutes ago' "$L/spool.jsonl"; run
chk "old spool: exit 1" '[ $RC = 1 ]'
chk "old spool: says stuck" 'grep -q "spool stuck" <<<"$OUT"'
fresh; for i in $(seq 51); do echo '{}'; done >"$L/spool.jsonl"; run
chk "51-line spool: exit 1" '[ $RC = 1 ]'
fresh; for i in $(seq 50); do echo '{}'; done >"$L/spool.jsonl"; run
chk "50-line spool: exit 0" '[ $RC = 0 ]'
fresh; echo 'not json' >>"$L/master.jsonl"; run
chk "bad line: exit 1" '[ $RC = 1 ]'
chk "bad line: clear message" 'grep -q "bad input" <<<"$OUT"'
OUT=$(MASTER_LOG_DIR=$T/nope "$S" 2>&1); RC=$?
chk "missing dir: exit 1" '[ $RC = 1 ]'
chk "missing dir: clear message" 'grep -q "not a folder" <<<"$OUT"'
fresh; sed -i '2d' "$L/master.jsonl"; : >"$T/pain.log"; run
chk "plain run: no pain call" '[ ! -s $T/pain.log ]'
OUT=$(MASTER_LOG_DIR=$L PAIN_CMD=$T/pain PAIN_RAISE=1 "$S" 2>&1)
chk "PAIN_RAISE=1: one pain call" '[ "$(wc -l <$T/pain.log)" = 1 ]'
chk "kind and source" 'grep -q -- "--kind master_log_health --source master-log" $T/pain.log'
fresh; : >"$T/pain.log"
OUT=$(MASTER_LOG_DIR=$L PAIN_CMD=$T/pain PAIN_RAISE=1 "$S" 2>&1)
chk "healthy + PAIN_RAISE=1: no call" '[ ! -s $T/pain.log ]'
echo "$P passed, $F failed"
[ "$F" = 0 ]
