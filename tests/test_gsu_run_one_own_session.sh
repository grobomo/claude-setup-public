#!/bin/bash
# #3781: a step child in its own session (setsid) that keeps stdout
# open must not block run_one or the "== step N exit" line.
# Runs the real run_one/run_steps text of the script, no root.
S=modules/claude/gsu-run/claude-sudo-window.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
{ sed -n '/^stop_asked()/p' "$S"; sed -n '/^say()/p' "$S"
  sed -n '/^box()/p' "$S"
  sed -n '/^run_one() {/,/^}/p' "$S"
  sed -n '/^run_steps() {/,/^}/p' "$S"; } > "$T/fn.sh"
STOP=$T/none; sed -i "s/lim=600/lim=2/g" "$T/fn.sh"
# case 1: setsid child keeps stdout open
D=$T/d1; mkdir "$D"; : > "$D/run.log"
cat > "$T/c1.sh" <<EOT
. "$T/fn.sh"; STOP="$STOP"; LINE=--
lim=2; : > "$D/run.log"
s=\$(date +%s); run_one "$D" no "echo hi; setsid sleep 60.$$ >&1 & sleep 30" || true
echo "t=\$((\$(date +%s)-s)) rc=\$rc why=\$why"
EOT
out=$(timeout 40 bash "$T/c1.sh" 2>&1); echo "$out" | tail -2
t=$(echo "$out" | sed -n 's/.*t=\([0-9]*\) rc=.*/\1/p')
[ -n "$t" ] && [ "$t" -le 15 ] && echo "$out" | grep -q 'rc=[1-9].*why=time limit' \
  && ok "run_one returns within 15 s, time limit" || bad "run_one blocked or wrong why: $out"
# case 2: run_steps writes the exit line
D=$T/d2; mkdir "$D"; : > "$D/run.log"
echo "\$ gsu-run echo hi; setsid sleep 60.$$ >&1 & sleep 30" > "$D/plan.md"
cat > "$T/c2.sh" <<EOT
. "$T/fn.sh"; STOP="$STOP"; LINE=--; lim=2
set +e; run_steps "$D" >/dev/null
EOT
timeout 40 bash "$T/c2.sh" >/dev/null 2>&1
grep -q '^== step 1 exit [1-9][0-9]* (time limit)' "$D/run.log" \
  && ok "step 1 exit line written" || { bad "no exit line"; cat "$D/run.log"; }
# case 3: a normal step keeps every line with '| '
D=$T/d3; mkdir "$D"; : > "$D/run.log"
echo '$ gsu-run echo one; echo two >&2' > "$D/plan.md"
sed "s#$T/d2#$T/d3#" "$T/c2.sh" > "$T/c3.sh"; timeout 40 bash "$T/c3.sh" >/dev/null 2>&1
grep -qx '| one' "$D/run.log" && grep -qx '| two' "$D/run.log" \
  && grep -q '^== step 1 exit 0$' "$D/run.log" \
  && ok "normal step output prefixed" || { bad "prefix"; cat "$D/run.log"; }
exit $fail
