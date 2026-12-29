#!/bin/bash
# Test for tools/retest-refused-done (#3886): fake flags file, fake
# route-act, fake title command, fake health check.
cd "$(dirname "$0")/.." || exit 1
R=$PWD
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

cat > "$T/act" <<'X'
#!/bin/bash
echo "$*" >> "$ACT_LOG"
X
cat > "$T/title" <<'X'
#!/bin/bash
case $1 in
  1) echo "P1 health: passer failing" ;;
  2) echo "P1 health: failer failing" ;;
  3) echo "P1 health: ghost failing" ;;
  4) echo "P1 health: crasher failing" ;;
  5) echo "Some other card" ;;
esac
X
cat > "$T/chk" <<'X'
#!/bin/bash
[ "$1" = --run ] || exit 9
case $2 in
  passer) echo "passer: ok"; exit 0 ;;
  failer) echo "failer: disk 97 percent"; exit 1 ;;
  ghost) echo "unknown check: ghost (see --list)" >&2; exit 2 ;;
  *) echo boom >&2; exit 139 ;;
esac
X
chmod +x "$T/act" "$T/title" "$T/chk"
export STATE_DIR=$T ROUTE_FLAGS=$T/flags.jsonl ROUTE_OUT=$T/routes \
  ACT_LOG=$T/act.log RETEST_ACT=$T/act RETEST_TITLE_CMD=$T/title \
  RETEST_CHECK_CMD=$T/chk
row() { printf '{"t": 1, "card": %s, "kind": "done", "refused": "bad", "text": "x"}\n' "$1"; }
: > "$ACT_LOG"

row 1 > "$ROUTE_FLAGS"
python3 -I tools/retest-refused-done 2> "$T/err"
check "1 pass -> one verify naming the kept output" \
  '[ "$(cat $ACT_LOG)" = "verify 1 $T/routes/1.out" ]'

: > "$ACT_LOG"; row 2 > "$ROUTE_FLAGS"
python3 -I tools/retest-refused-done 2> "$T/err"
check "2 still fails -> note with the line, then relabel" \
  'grep -q "^note 2 .*failer: disk 97 percent" $ACT_LOG && grep -qx "relabel 2" $ACT_LOG && [ "$(wc -l < $ACT_LOG)" = 2 ]'

: > "$ACT_LOG"; row 3 > "$ROUTE_FLAGS"
python3 -I tools/retest-refused-done 2> "$T/err"
check "3 no check -> note asking for a done-test, relabel" \
  'grep -q "^note 3 .*runnable done-test" $ACT_LOG && grep -qx "relabel 3" $ACT_LOG'

: > "$ACT_LOG"; row 4 > "$ROUTE_FLAGS"
python3 -I tools/retest-refused-done 2> "$T/err"
check "4 crash -> no act, one log line, no mark" \
  '[ ! -s $ACT_LOG ] && [ "$(wc -l < $T/err)" = 1 ] && ! grep -q retested $ROUTE_FLAGS'

: > "$ACT_LOG"; row 5 > "$ROUTE_FLAGS"
python3 -I tools/retest-refused-done 2> "$T/err"
python3 -I tools/retest-refused-done 2> "$T/err"
check "5 other card -> left alone, looked up once" \
  '[ ! -s $ACT_LOG ] && [ "$(cat $T/retest-skip.txt)" = 5 ]'

: > "$ACT_LOG"; row 1 > "$ROUTE_FLAGS"
python3 -I tools/retest-refused-done 2> "$T/err"; : > "$ACT_LOG"
python3 -I tools/retest-refused-done 2> "$T/err"
check "6 handled row is not retested again" '[ ! -s $ACT_LOG ]'

: > "$ACT_LOG"; row 4 > "$ROUTE_FLAGS"; rm -f "$T/retest-fails.txt"
for _ in 1 2 3; do python3 -I tools/retest-refused-done 2> "$T/err"; done
check "6b 3 failed ticks -> error row, stderr line, no act" \
  '[ ! -s $ACT_LOG ] && grep -q "\"retest-error\".*\"error\"" $ROUTE_FLAGS && grep -q "left to the manager" $T/err'
python3 -I tools/retest-refused-done 2> "$T/err"
check "6c after the error row the card is not run again" '[ ! -s $T/err ]'

now=$(date +%s)
{ printf '{"t": %s, "card": 1, "kind": "done", "refused": "bad"}\n' "$now"
  printf '{"t": %s, "card": 1, "kind": "retested", "worker": "retest", "text": "verify"}\n' "$now"
} > "$T/marked"
export ROUTE_FLAGS=$T/marked
# shellcheck disable=SC2034
n=$(python3 -I - "$R" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("k", sys.argv[1] + "/modules/claude/continuous-work/keep-working-on-stop.py")
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(len(m.new_flags(peek=True)))
PY
)
check "7 stop hook hides a refused row the tester marked" '[ "$n" = 0 ]'
printf '{"t": %s, "card": 1, "kind": "done", "refused": "bad"}\n' "$(date +%s)" > "$T/only"
export ROUTE_FLAGS=$T/only
# shellcheck disable=SC2034
n=$(python3 -I - "$R" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("k", sys.argv[1] + "/modules/claude/continuous-work/keep-working-on-stop.py")
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(len(m.new_flags(peek=True)))
PY
)
check "7b unmarked refused row still shown" '[ "$n" = 1 ]'
now=$(date +%s)
{ printf '{"t": %s, "card": 1, "kind": "done", "refused": "bad"}\n' "$now"
  printf '{"t": %s, "card": 1, "kind": "retest-error", "worker": "retest", "text": "error"}\n' "$now"
} > "$T/errored"
export ROUTE_FLAGS=$T/errored
# shellcheck disable=SC2034
n=$(python3 -I - "$R" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("k", sys.argv[1] + "/modules/claude/continuous-work/keep-working-on-stop.py")
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(sum(1 for r in m.new_flags(peek=True) if r.get("kind") == "done"))
PY
)
check "7c after 3 failed ticks the stop hook still shows the refused row" '[ "$n" = 1 ]'

check "8 job file starts the tool" 'grep -q "tools/retest-refused-done" modules/clock/user-jobs-fast.d/retest-refused-done && [ -x modules/clock/user-jobs-fast.d/retest-refused-done ]'
exit $fail
