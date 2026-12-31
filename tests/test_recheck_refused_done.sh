#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test for tools/recheck-refused-done (#4685): fake flags file, fake
# route-act, fake title command, fake gh, a throwaway git repo as "main".
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

G=$T/repo; mkdir -p "$G/tools"
git -C "$G" init -q -b main
git -C "$G" -c user.name=t -c user.email=t@t config commit.gpgsign false
printf 'a\nb\nc\n' > "$G/tools/thing.py"
git -C "$G" add . && git -C "$G" -c user.name=t -c user.email=t@t commit -qm one
SHA=$(git -C "$G" rev-parse --short=9 HEAD)
git -C "$G" checkout -qb side
echo x > "$G/x"; git -C "$G" add x
git -C "$G" -c user.name=t -c user.email=t@t commit -qm two
OFF=$(git -C "$G" rev-parse --short=9 HEAD)   # not on main
git -C "$G" checkout -q main

cat > "$T/act" <<'X'
#!/bin/bash
echo "$*" >> "$ACT_LOG"
X
cat > "$T/title" <<'X'
#!/bin/bash
[ "$1" = 9 ] && echo "P1 health: x failing" || echo "Some card"
X
cat > "$T/gh" <<'X'
#!/bin/bash
# api repos/O/R/issues/N --silent | pr view N -R O/R [--json state -q .state]
if [ "$1" = api ]; then
  case $2 in
    */pulls/999) echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
    */pulls/500) echo "gh: Bad Gateway (HTTP 502)" >&2; exit 1 ;;
    *) exit 0 ;;
  esac
fi
n=$3
case $n in
  100) echo MERGED ;;
  101) echo OPEN ;;
  *) exit 1 ;;
esac
X
chmod +x "$T/act" "$T/title" "$T/gh"
export STATE_DIR=$T ROUTE_FLAGS=$T/flags.jsonl ROUTE_OUT=$T/routes ACT_LOG=$T/act.log \
  RECHECK_ACT=$T/act RECHECK_TITLE_CMD=$T/title RECHECK_GH=$T/gh GH=$T/gh \
  CLAIM_GATE_GIT_DIR=$G RECHECK_MAIN_REF=main
row() { printf '{"t": 1, "card": %s, "kind": "done", "refused": "gate said no", "full": "DONE ALREADY: done in x/y#%s, commit %s, tools/thing.py:2 %s"}\n' "$1" "$2" "$SHA" "$3"; }
run() { python3 -I tools/recheck-refused-done 2> "$T/err"; }
: > "$ACT_LOG"

# 1 merged PR + sha on main + path:line: verified, no manager step
row 1 100 "" > "$ROUTE_FLAGS"; run
check "1 good evidence -> note, then verify with the kept output" \
  'grep -q "^note 1 .*x/y#100 ok.*tools/thing.py:2 ok" $ACT_LOG && grep -qx "verify 1 $T/routes/1.out" $ACT_LOG && grep -q "\"rechecked\"" $ROUTE_FLAGS'
run
check "1b handled row is not checked again" '[ "$(wc -l < $ACT_LOG)" = 2 ]'

# 2 missing path: back to the worker once with the gate reason
: > "$ACT_LOG"; row 2 100 "tools/nope.py:3" > "$ROUTE_FLAGS"; run
check "2 missing path -> note with gate reason + path, relabel, recheck-back" \
  'grep -q "^note 2 .*gate said no.*tools/nope.py:3: file not found" $ACT_LOG && grep -qx "relabel 2" $ACT_LOG && ! grep -q "^verify" $ACT_LOG && grep -q recheck-back $ROUTE_FLAGS'

# 3 the second refused row of the same card: left to the manager, no act
: > "$ACT_LOG"; row 2 100 "tools/nope.py:3" >> "$ROUTE_FLAGS"; run
check "3 second refusal -> no act, recheck-skip row" \
  '[ ! -s $ACT_LOG ] && grep -q recheck-skip $ROUTE_FLAGS'
run
check "3b skipped row is not rechecked" '[ ! -s $ACT_LOG ]'

# 4 PR still open
: > "$ACT_LOG"; row 4 101 "" > "$ROUTE_FLAGS"; run
check "4 open PR -> back, says not merged" \
  'grep -q "x/y#101: the PR is OPEN, not merged" $ACT_LOG && grep -qx "relabel 4" $ACT_LOG'

# 5 sha not on main
: > "$ACT_LOG"
printf '{"t":1,"card":5,"kind":"done","refused":"r","full":"DONE ALREADY: see %s"}\n' "$OFF" > "$ROUTE_FLAGS"; run
check "5 sha off main -> back" 'grep -q "$OFF: not on main" $ACT_LOG && grep -qx "relabel 5" $ACT_LOG'

# 6 no evidence tokens
: > "$ACT_LOG"
printf '{"t":1,"card":6,"kind":"done","refused":"r","full":"DONE ALREADY: Nothing left on this card."}\n' > "$ROUTE_FLAGS"; run
check "6 no tokens -> back" 'grep -q "no PR, commit sha or path" $ACT_LOG && grep -qx "relabel 6" $ACT_LOG'

# 7 a P1 health card is left to retest-refused-done
: > "$ACT_LOG"; row 9 100 "" > "$ROUTE_FLAGS"; run
check "7 health card -> untouched" '[ ! -s $ACT_LOG ] && ! grep -q rechecked $ROUTE_FLAGS'

# 8 crash of route-act: nothing marked, 3 ticks -> recheck-skip
: > "$ACT_LOG"; row 1 100 "" > "$ROUTE_FLAGS"
printf '#!/bin/bash\nexit 1\n' > "$T/act"
for _ in 1 2 3; do run; done
check "8 act crash -> no handled row until the 3rd tick, then recheck-skip" \
  'grep -c recheck-skip $ROUTE_FLAGS | grep -qx 1 && ! grep -q rechecked $ROUTE_FLAGS'

# 9 gh fails on a PR token (outage, not a 404): not verified, retried, no act
: > "$ACT_LOG"; row 1 500 "" > "$ROUTE_FLAGS"; printf '#!/bin/bash\necho "$*" >> "$ACT_LOG"\n' > "$T/act"
run
check "9 gh error on a PR token -> no verify, no relabel, no handled row" \
  '[ ! -s $ACT_LOG ] && ! grep -q rechecked $ROUTE_FLAGS && grep -q "gh could not check" $T/err'

# 10 a real issue number (404 on pulls) still passes the PR check
: > "$ACT_LOG"; row 1 999 "" > "$ROUTE_FLAGS"; run
check "10 issue ref (404) is not an error" 'grep -qx "verify 1 $T/routes/1.out" $ACT_LOG'
exit $fail
