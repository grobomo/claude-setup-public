#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test for tools/chore-agent (#4833): lock, caps, result file, health line,
# and one scheduled run that closes a refused DONE ALREADY with "ok WHAT".
cd "$(dirname "$0")/.." || exit 1
R=$PWD
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; echo "     out: $out"; fail=$((fail+1)); fi; }
export STATE_DIR=$T/st ROUTE_FLAGS=$T/st/worker-flags.jsonl ROUTE_OUT=$T/out
mkdir -p "$T/st" "$T/out"
CA="python3 -I tools/chore-agent"
NOW=1800000000; export CHORE_NOW=$NOW
# shellcheck disable=SC2034 # J, rc are read inside check eval strings
J=$T/st/chore-agents/refused-done.json

# 1 the real kind closes a refused DONE ALREADY: fake route-act and gh-free evidence (a path:LINE)
cat > "$T/act" <<'X'
#!/bin/bash
echo "$*" >> "$ACT_LOG"
X
cat > "$T/title" <<'X'
#!/bin/bash
echo "Some card"
X
chmod +x "$T/act" "$T/title"
G=$T/repo; mkdir -p "$G/tools"; printf 'a\nb\n' > "$G/tools/thing.py"
cat > "$T/gh" <<'X'
#!/bin/bash
echo MERGED
X
chmod +x "$T/gh"
export CLAIM_GATE_GIT_DIR=$G RECHECK_GH=$T/gh GH=$T/gh ACT_LOG=$T/act.log RECHECK_ACT=$T/act RECHECK_TITLE_CMD=$T/title
echo '{"t":1,"card":77,"kind":"done","refused":"no evidence","full":"DONE ALREADY: done in x/y#100, tools/thing.py:2"}' > "$ROUTE_FLAGS"
out=$($CA refused-done); rc=$?
check "1 run prints ok WHAT" '[ $rc = 0 ] && [[ $out == *"ok 1 closed"* ]]'
check "1 item verified through route-act" 'grep -q "^verify 77" "$ACT_LOG"'
check "1 result file written" 'grep -q "\"result\": \"ok 1 closed\"" "$J"'
out=$($CA refused-done)
check "1b next run: nothing left" '[[ $out == *"ok nothing to do"* ]] && [ "$(wc -l < "$ACT_LOG")" = 2 ]'
out=$($CA --facts | grep '^Chore agent refused-done')
check "2 health line" '[[ $out == "Chore agent refused-done: ok nothing to do at "*", 1 handled and 2 runs today" ]]'

# 3 a failing command is FAILED in the line, rc 1
out=$(CHORE_CMD='echo boom >&2; exit 3' $CA refused-done); rc=$?
check "3 failed run" '[ $rc = 1 ] && [[ $out == *"failed rc=3 boom"* ]]'
out=$($CA --facts | grep '^Chore agent refused-done')
check "3 line says FAILED" '[[ $out == *"Chore agent refused-done: FAILED rc=3 boom"* ]]'

# 4 run cap
out=$(CHORE_CMD='sleep 5' CHORE_TIMEOUT=1 $CA refused-done); rc=$?
check "4 run cap" '[ $rc = 1 ] && [[ $out == *"failed run cap 1 s hit"* ]]'

# 5 daily cap: no run
out=$(CHORE_CMD="touch $T/ran" CHORE_MAX_RUNS=4 $CA refused-done); rm -f "$T/ran"
out=$(CHORE_CMD="touch $T/ran" CHORE_MAX_RUNS=4 $CA refused-done); rc=$?
check "5 daily cap stops the run" '[ $rc = 1 ] && [[ $out == *"failed daily cap 4 runs reached"* ]] && [ ! -e "$T/ran" ]'
# next day: counter resets
out=$(CHORE_NOW=$((NOW + 86400)) CHORE_CMD=true CHORE_MAX_RUNS=4 $CA refused-done)
check "5b next day runs again" '[[ $out == *"ok nothing to do"* ]]'

# 6 lock: a held lock ends the run at once
( flock -n 9 || exit; sleep 3 ) 9>"$T/st/chore-agents/refused-done.lock" &
sleep 0.5
out=$(CHORE_CMD="touch $T/ran2" $CA refused-done); rc=$?
check "6 lock held: busy, no run" '[ $rc = 0 ] && [[ $out == *busy* ]] && [ ! -e "$T/ran2" ]'
wait

# 7 stale and never-ran lines
out=$(CHORE_NOW=$((NOW + 86400 + 3600)) $CA --facts | grep '^Chore agent refused-done')
check "7 old result is STALE" '[[ $out == *STALE* ]]'
out=$(STATE_DIR=$T/none $CA --facts | grep '^Chore agent refused-done')
check "7b never ran" '[[ $out == *"never ran"* ]]'
out=$($CA nosuch 2>&1)
# shellcheck disable=SC2034 # rc read in the check eval
rc=$?
check "8 unknown kind refused" '[ $rc = 2 ]'

# 9 show-session-facts prints the line; the timer job starts chore-agent
out=$(CHORE_FACTS_CMD="python3 -I $R/tools/chore-agent --facts" PACE_CMD='' MEMHOGS_CMD='' FLEET_BUSY_CMD='' PLANNER_FACTS='' SECRETARY_CMD='' GROUP_STATUS_CMD='' AFTER_DEPLOY_CMD='' BOARD_CMD=true HOME=$T PROJECT_DIR=$R SYSTEMCTL_CMD=true SESSION_HEADLESS=0 sh modules/claude/continuous-work/show-session-facts.sh </dev/null 2>&1)
check "9 facts script shows the chore line" '[[ $out == *"- Chore agent refused-done: "* ]]'
check "9b job runs chore-agent refused-done" 'grep -q "tools/chore-agent\" refused-done" modules/clock/user-jobs-fast.d/recheck-refused-done'
check "9c tools README has a row" 'grep -q "^- \`chore-agent\`" tools/README.md'
[ $fail = 0 ] && echo "all ok" || echo "$fail FAILED"
exit $fail
