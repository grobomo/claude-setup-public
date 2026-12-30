#!/bin/bash
# shellcheck disable=SC2016,SC2034
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4163 (RCA 0066): tools/doing, the task-line timer and pin-worker keep a
# manager off a card a worker is pinned to.
D=$(cd "$(dirname "$0")/.." && pwd)
DO=${DO:-$D/tools/doing}
TL=${TL:-$D/modules/claude/continuous-work/write-task-line-from-transcript.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T/state CLAUDE_STATUS_NAME=mgr CLAUDE_AGENT=claude BOARD_CMD=
mkdir -p "$STATE_DIR/PIN"; echo 1199 >"$STATE_DIR/PIN/claude6"
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
OUT=$("$DO" "#1199 Posting reply" 2>&1); rc=$?
chk "doing refuses a pinned card" '[ $rc -eq 1 ] && [[ $OUT == *"pinned to claude6"* ]] && ! grep -rq 1199 "$STATE_DIR/status" 2>/dev/null'
OUT=$("$DO" --take "#1199 Posting reply" 2>&1); rc=$?
chk "doing --take does not override a pin" '[ $rc -eq 1 ]'
OUT=$("$DO" "#1200 Unpinned manager card" 2>&1); rc=$?
chk "doing accepts an unpinned card" '[ $rc -eq 0 ] && grep -rq "#1200" "$STATE_DIR/status"'
OUT=$(CLAUDE_STATUS_NAME=claude6 "$DO" "#1199 My own pin" 2>&1); rc=$?
chk "the pinned worker itself may set its card" '[ $rc -eq 0 ]'
cat >"$T/t.py" <<'P'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("tl", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
calls = []
def runner(*a, **k):
    calls.append(a); raise SystemExit("runner called")
print(m.write(sys.argv[2], runner=runner))
P
OUT=$(python3 -I "$T/t.py" "$TL" "#1199 Posting reply" 2>&1)
chk "timer write() refuses a pinned card, no doing call" '[[ $OUT == *"pinned to claude6"* ]]'
OUT=$(python3 -I "$T/t.py" "$TL" "#1200 Fine" 2>&1)
chk "timer write() goes on for an unpinned card" '[[ $OUT == *"runner called"* || $OUT == *"task line"* ]]'
# pin-worker: a manager-labelled card is not pinned
printf '#!/bin/sh\necho "$LABELS"\n' >"$T/lab"; chmod +x "$T/lab"
OUT=$(LABELS=$'manager\nbug' PIN_LABELS_CMD=$T/lab PIN_LABEL_CMD=true "$D/tools/pin-worker" claude7 55 2>&1); rc=$?
chk "pin-worker refuses a manager-labelled card" '[ $rc -eq 1 ] && [ ! -e "$STATE_DIR/PIN/claude7" ]'
OUT=$(LABELS=worker-ok PIN_LABELS_CMD=$T/lab PIN_LABEL_CMD=true "$D/tools/pin-worker" claude7 56 2>&1); rc=$?
chk "pin-worker pins a worker card" '[ $rc -eq 0 ] && [ "$(cat "$STATE_DIR/PIN/claude7")" = 56 ]'
echo "$P passed, $F failed"; [ $F -eq 0 ]
