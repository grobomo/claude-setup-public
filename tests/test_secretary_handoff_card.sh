#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4708 (dl-01244545, RCA 0066): a secretary hand-off for a card that
# is not an open manager card names SECRETARY_CARD ('#S reply on #N'),
# and the line passes check-office.py rule_breaks (no
# rule:worker-card). status names a closed or unlabelled
# SECRETARY_CARD. Hermetic: fake gh, fake label reader, no board.
# shellcheck disable=SC2016
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
# fake gh api repos/o/r/issues/N: closed if in $T/closed, manager
# label if in $T/mgr, else open and unlabelled
cat > "$T/gh" <<'G'
#!/bin/sh
n=${2##*/}
if grep -qx "$n" "$T/closed" 2>/dev/null; then echo '{"state":"closed","labels":[]}'
elif grep -qx "$n" "$T/mgr" 2>/dev/null; then echo '{"state":"open","labels":[{"name":"manager"}]}'
else echo '{"state":"open","labels":[]}'; fi
G
# fake label reader for check-office.py (same data, one per line)
cat > "$T/labs" <<'G'
#!/bin/sh
n=$(eval echo \${$#})
grep -qx "$n" "$T/mgr" 2>/dev/null && echo manager
exit 0
G
chmod +x "$T/gh" "$T/labs"
: > "$T/closed"; printf '%s\n' 900 83 > "$T/mgr"
export T CLAUDE_AGENT=claude GH=$T/gh REPO=o/r SECRETARY_DB=$T/s.db BOARD_CMD=true PAIN_CMD=true
export CLAUDE_STATUS_NAME=t1 BOARD_SNAPSHOT=$T/snap SECRETARY_CARD=900 BOARD_CONFIG=$T/none
printf '%s\n' "#81 [Now] Worker card {claude2}" > "$T/snap"
S="python3 -I $ROOT/tools/secretary"
RCS="python3 -I $ROOT/modules/claude/continuous-work/record-claude-status.py"
TK=$T/status/t1.task
tk() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["task"])' "$TK" 2>/dev/null; }
# rule_breaks on the current task line -> its keys, one per line
rules() {
  STATE_DIR=$T TRANSCRIPT_DIR=$T/none RULE_LABELS_CMD=$T/labs python3 -I - "$ROOT" <<'P'
import importlib.util, sys, time
sp = importlib.util.spec_from_file_location("co", sys.argv[1] + "/modules/claude/office-watchdog/check-office.py")
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
print("\n".join(m.rule_breaks(int(time.time()), 0)))
P
}
$S status >/dev/null
add() {
  python3 -I - "$SECRETARY_DB" "$@" <<'P'
import sqlite3, sys
db, kind, n, t, b = sys.argv[1:6]
c = sqlite3.connect(db)
c.execute("INSERT INTO items(gh_key,kind,issue,title,body,created,repo) VALUES(?,?,?,?,?,'2020-01-01T00:00:00Z','o/r')",
          (f"{kind}:{n}:{t}", kind, int(n), t, b))
c.commit()
P
}
nextid() { out=$($S next); id=$(echo "$out" | sed -n 's/^ITEM \([0-9]*\).*/\1/p'); }
start() { STATE_DIR=$T $RCS --task "#83 main work"; }

# 0 cross check baseline: the old line on a worker card breaks the rule
STATE_DIR=$T $RCS --hand "#81 reading your comment"
out=$(rules)
check "0 old '#81 reading your comment' is rule:worker-card" '[[ "$out" == *rule:worker-card* ]]'

# 1 comment on a worker's card
start; add comment 81 "Worker card" "please look"; nextid
check "1 worker card: '#900 reply on #81'" '[ "$(tk)" = "#900 reply on #81" ]'
out=$(rules)
check "1b rule_breaks: no rule:worker-card" '[[ "$out" != *rule:worker-card* ]]'
$S "done" "$id" ok >/dev/null

# 2 comment on an open card without the manager label
add comment 82 "Plain card" "hi"; nextid
check "2 unlabelled card: '#900 reply on #82'" '[ "$(tk)" = "#900 reply on #82" ]'
$S "done" "$id" ok >/dev/null

# 3 run item for an unlabelled card
add run 84 "gsu run 2026-12-31 finished: ok" "x"; nextid
check "3 run item: '#900 gsu run result: ok'" '[ "$(tk)" = "#900 gsu run result: ok" ]'
out=$(rules)
check "3b rule_breaks: no rule:worker-card" '[[ "$out" != *rule:worker-card* ]]'
$S "done" "$id" ok >/dev/null

# 4 a comment on a manager card keeps its own number
add comment 83 "Mgr card" "hi"; nextid
check "4 manager card keeps its own number" '[[ "$(tk)" == "#83 "* ]]'
$S "done" "$id" ok >/dev/null

# 5 worker flag on a worker card, line at most 60 chars
add comment 81 "A very long worker card title that goes on and on and on" "FLAG: x"; nextid
check "5 flag: names #900 and #81, <= 60 chars" '[[ "$(tk)" == "#900 worker flag #81: "* ]] && [ "$(tk | wc -c)" -le 61 ]'
$S "done" "$id" ok >/dev/null

# 6 heartbeat: status names a closed or unlabelled SECRETARY_CARD
out=$($S status)
check "6 ok card: no note" '[[ "$out" != *"hand card"* ]]'
echo 900 > "$T/closed"; out=$($S status)
check "6b closed: 'hand card #900 closed'" '[[ "$out" == *"hand card #900 closed"* ]]'
: > "$T/closed"; echo 83 > "$T/mgr"; out=$($S status)
check "6c unlabelled: 'hand card #900 not manager'" '[[ "$out" == *"hand card #900 not manager"* ]]'

# 7 board.env SECRETARY_CARD= is read when the env is unset
echo "SECRETARY_CARD=901" > "$T/board.env"
out=$(SECRETARY_CARD='' BOARD_CONFIG="$T/board.env" python3 -I "$ROOT/tools/secretary" status)
check "7 board.env value used" '[[ "$out" == *"hand card #901 not manager"* ]]'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
