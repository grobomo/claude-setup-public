#!/bin/sh
# ok/no always return 0, so `A && ok || no` is a safe if/else.
# shellcheck disable=SC2015
# Tests for retire-ran-sudo-plans.sh (#107). Fake logs, no root.
set -u
S=$(cd "$(dirname "$0")/.." && pwd)/retire-ran-sudo-plans.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); echo "  ok    $1"; }
no() { fail=$((fail+1)); echo "  FAIL  $1"; }
P=$T/st/sudo-plans; D=$T/st/sudo-plans-done; L=$T/log
mkdir -p "$P" "$L/w1" "$L/w2" "$L/w3"
run() { STATE_DIR=$T/st ROOT_LOG=$L sh "$S" >"$T/out" 2>&1; }

# w1: a and b ran OK; c failed; private step OK; if-ok skipped
cat > "$L/w1/run.log" <<'L1'
== step 1 (gsu-run): echo a
== step 1 exit 0
== step 2 (gsu-check): echo b
== step 2 exit 0
== step 3 (gsu-run): echo c
== step 3 exit 1
== step 4 (private, output not saved): echo p
== step 4 exit 0
== step 5 skipped (check was 0): echo s
L1
# w2: only d ran OK; w3: only e ran OK
printf '== step 1 (gsu-run): echo d\n== step 1 exit 0\n' > "$L/w2/run.log"
printf '== step 1 (gsu-run): echo e\n== step 1 exit 0\n' > "$L/w3/run.log"
mk() { n=$1; shift; printf '# plan %s\n' "$n" > "$P/$n"
  for s in "$@"; do printf '%s\n' "$s" >> "$P/$n"; done
  touch -d '2000-01-01' "$P/$n"; }  # written before the runs
mk good.md '$ gsu-run echo a' '$ gsu-check echo b'
mk priv.md '$ gsu-run-private echo p' '$ gsu-if-ok echo s'
mk failed.md '$ gsu-run echo a' '$ gsu-run echo c'
mk never.md '$ gsu-run echo z'
mk split.md '$ gsu-run echo d' '$ gsu-run echo e'
mk sudo.md '$ sudo echo a'
mk prefix.md '$ gsu-run echo'
run; rc=$?
[ $rc -eq 0 ] && ok "R1 exit 0" || no "R1 exit $rc"
[ -f "$D/w1-good.md" ] && [ ! -e "$P/good.md" ] \
  && ok "R2 all steps exit 0 in one window: moved, window in name" \
  || no "R2 good.md not moved"
[ -f "$D/w1-priv.md" ] && ok "R3 private step counts; skipped if-ok is optional" \
  || no "R3 priv.md not moved"
for n in failed never split sudo prefix; do
  [ -f "$P/$n.md" ] && ok "R4 $n.md stays" || no "R4 $n.md moved"
done
grep -q 'moved good.md: all steps ran OK in window w1' "$T/out" \
  && ok "R5 says what it moved" || no "R5 out: $(cat "$T/out")"
# R6: same name again: an existing done file is never overwritten
echo keep > "$D/w1-x.md"; mk x.md '$ gsu-run echo a'; run
[ "$(cat "$D/w1-x.md")" = keep ] && [ ! -e "$P/x.md" ] \
  && [ "$(c=0; for x in "$D"/*x.md; do [ -e "$x" ] && c=$((c+1)); done; echo $c)" -eq 2 ] \
  && ok "R6 no overwrite of an existing done file" || no "R6"
# R7: no plans folder, unreadable logs: quiet exit 0
STATE_DIR=$T/none ROOT_LOG=$T/nolog sh "$S" >"$T/out" 2>&1; rc=$?
[ $rc -eq 0 ] && [ ! -s "$T/out" ] && ok "R7 nothing to do: exit 0, silent" \
  || no "R7 rc=$rc"
# R8: a plan written AFTER its only OK run waits for its own run
mk new.md '$ gsu-run echo e'; touch "$P/new.md"; run
[ -f "$P/new.md" ] && ok "R8 plan newer than the OK run: stays" \
  || no "R8 new.md moved by an older run"
echo "passed: $pass failed: $fail"; [ $fail -eq 0 ]
