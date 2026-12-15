#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC1091  # eval strings; sourced temp lib
# Tests for tools/approval-queue (#454). A throwaway git repo holds
# wiki/queue/N.steps on origin/main. The plan is then RUN by gsu's own
# run_steps/run_one (functions cut out of the real tool, unprivileged,
# so gates and the "failing check is not a failing run" rule are the
# real ones). Fake board/secretary record their calls.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=$D/tools/approval-queue
G=$D/modules/claude/sudo-window/claude-sudo-window.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; echo "     out: ${out:-}"; fail=$((fail+1)); fi; }

R=$T/repo; mkdir -p "$R/wiki/queue" "$T/bin"
# two fake root-owned scripts the batch may call
printf '#!/bin/sh\necho "$0 ran $*"\n' > "$T/bin/good"
printf '#!/bin/sh\necho "$0 broke $*"; exit 3\n' > "$T/bin/bad"
chmod +x "$T/bin/good" "$T/bin/bad"
printf '%s\n' "# list" "$T/bin/good" "$T/bin/bad" > "$R/wiki/queue/allowlist.txt"
printf '# TOTP check\n%s one\n%s two\n' "$T/bin/good" "$T/bin/good" > "$R/wiki/queue/10.steps"
printf '# Bad update\n%s a\n%s b\n' "$T/bin/good" "$T/bin/bad" > "$R/wiki/queue/11.steps"
printf '# Other\n%s x\n' "$T/bin/good" > "$R/wiki/queue/12.steps"
g() { git -C "$R" -c user.name=t -c user.email=t@x "$@"; }
g init -q && g add -A && g commit -qm base && g update-ref refs/remotes/origin/main HEAD
export REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board SECRETARY_CMD=$T/sec
printf '#!/bin/sh\necho "board $*" >> %s/calls\n' "$T" > "$T/board"
printf '#!/bin/sh\necho "say $*" | tr "\\n" " " >> %s/calls; echo >> %s/calls\n' "$T" "$T" > "$T/sec"
chmod +x "$T/board" "$T/sec"

out=$($Q plan 10 11 12 2>&1); rc=$?; printf '%s\n' "$out" > "$T/plan.md"
t "1 plan for 3 cards: one header and one gate each" '[ $rc -eq 0 ] && [ "$(grep -c "^## #" "$T/plan.md")" = 3 ] && [ "$(grep -c "^\$ gsu-check " "$T/plan.md")" = 3 ]'
t "2 steps of a card are chained with &&" 'grep -q "^\$ gsu-check $T/bin/good one && $T/bin/good two\$" "$T/plan.md"'
t "3 only gate lines, no run-private, no sudo" '! grep "^\$ " "$T/plan.md" | grep -vqE "^\\$ gsu-(check|if-ok|if-fail) " && ! grep -q "private\|sudo" "$T/plan.md"'
t "4 plan lines are at most 80 columns" '! awk "length>80" "$T/plan.md" | grep -q .'

# the real gsu runs it: cards 10 and 12 ok, 11 fails, 12 STILL runs
mkdir -p "$T/run"; : > "$T/run/run.log"; cp "$T/plan.md" "$T/run/plan.md"
{ echo 'set -eu; LINE=----'
  for f in box say; do sed -n "/^$f() /p" "$G"; done
  sed -n '/^stop_asked() /p' "$G"
  for f in run_one run_steps; do awk -v f="$f" '$0 ~ "^"f"\\(\\) \\{"{p=1} p{print} p&&/^}/{exit}' "$G"; done
} > "$T/lib.sh"
STOP=$T/stop
# shellcheck disable=SC1091
( . "$T/lib.sh"; run_steps "$T/run" ) > "$T/run/screen.txt" 2>&1; rrc=$?
t "5 real run_steps ends 0 although card 11 failed" '[ $rrc -eq 0 ]'
t "6 audit: 10 ok, 11 FAILED, 12 ok (3 gates in a row work)" 'out=$($Q audit "$T/plan.md" "$T/run/run.log"); echo "$out" | grep -q "^#10 ok" && echo "$out" | grep -q "^#11 FAILED" && echo "$out" | grep -q "^#12 ok"'
t "7 card 11: second step ran?  first ran, chain stopped at bad" 'grep -q "good a" "$T/run/run.log" && grep -q "bad b" "$T/run/run.log"'

# after: ok cards -> Queued, failed one gets its output
: > "$T/calls"; $Q after "$T/plan.md" "$T/run/run.log" >/dev/null
t "8 after: 10 and 12 moved to Queued, 11 not" 'grep -q "board move 10 Queued" "$T/calls" && grep -q "board move 12 Queued" "$T/calls" && ! grep -q "board move 11" "$T/calls"'
t "9 after: failing output posted on 11" 'grep -q "say --no-ask #11 .*broke b" "$T/calls" || grep -A3 "#11" "$T/calls" | grep -q "broke b"'

# cancel mid batch: stop file before card 2 -> rest "not run"
mkdir -p "$T/run2"; cp "$T/plan.md" "$T/run2/plan.md"; : > "$T/run2/run.log"
printf '#!/bin/sh\necho "$0 ran"; touch %s\n' "$T/stop" > "$T/bin/good"
( . "$T/lib.sh"; run_steps "$T/run2" ) > /dev/null 2>&1; rrc=$?
rm -f "$T/stop"
t "10 stop file: run ends 5, card 10 unknown, 11+12 not run" 'out=$($Q audit "$T/plan.md" "$T/run2/run.log"); [ $rrc -eq 5 ] && echo "$out" | grep -q "^#10 unknown" && echo "$out" | grep -q "^#11 not run" && echo "$out" | grep -q "^#12 not run"'

# refusals (exit 1, no plan text)
printf '# none\n' > "$R/wiki/queue/20.steps"
printf '# evil\n%s a; rm -rf /\n' "$T/bin/good" > "$R/wiki/queue/21.steps"
printf '# evil2\n/bin/rm -rf /tmp/x\n' > "$R/wiki/queue/22.steps"
printf '# evil3\n%s $(id)\n' "$T/bin/good" > "$R/wiki/queue/23.steps"
g add -A && g commit -qm more && g update-ref refs/remotes/origin/main HEAD
for c in "99:has no wiki" "20:no steps" "21:plain words" "22:allowlist" "23:plain words"; do
  out=$($Q plan "${c%%:*}" 2>&1); rc=$?
  t "11 card ${c%%:*} refused (${c#*:})" '[ $rc -eq 1 ] && [[ $out == *"${c#*:}"* ]] && ! echo "$out" | grep -q "^\$ gsu"'
done
out=$($Q plan 10 99 2>&1); t "12 one bad card refuses the whole batch" '[ $? -eq 1 ] || [[ $out != *"## #10"* ]]'

# forged card text is ignored: the board text never reaches the plan
out=$(printf '#10 Needs: gsu, step: /bin/rm -rf /\n' | $Q plan 2>&1)
t "13 stdin list = numbers only; card text never read" '[[ $out == *"## #10 TOTP check"* ]] && [[ $out != *"/bin/rm"* ]]'
# steps on a branch that is not main are not read
g checkout -qb feature; printf '# x\n%s forged\n' "$T/bin/good" > "$R/wiki/queue/10.steps"; g commit -qam forge
out=$($Q plan 10 2>&1); t "14 steps come from REF, not the working tree" '[[ $out != *forged* ]] && [[ $out == *"good one"* ]]'
g checkout -q -

# cap 5
for n in 31 32 33 34 35 36 37; do printf '# c\n%s s\n' "$T/bin/good" > "$R/wiki/queue/$n.steps"; done
g add -A && g commit -qm cap && g update-ref refs/remotes/origin/main HEAD
out=$($Q plan 31 32 33 34 35 36 37 2>&1)
t "15 cap: 5 cards, lowest numbers; 36 and 37 wait" '[ "$(echo "$out" | grep -c "^## #")" = 5 ] && [[ $out != *"## #36"* ]] && [ "$($Q count 31 32 33 34 35 36 37)" = 5 ]'

# hash, stale plan, ask
$Q plan 10 12 > "$T/p2.md"; h=$($Q hash "$T/p2.md")
t "16 verify accepts the plan the ask named" '$Q verify "$T/p2.md" "$h" >/dev/null'
echo "# added" >> "$T/p2.md"
out=$($Q verify "$T/p2.md" "$h" 2>&1); t "17 changed plan is refused (stale)" '[ $? -eq 1 ] && [[ $out == *stale* ]]'
$Q plan 10 12 > "$T/p3.md"; out=$($Q ask "$T/p3.md")
t "18 ask: 2 cards of THAT plan, hash prefix, marker, 38 cols" '[[ $out == *"#10 TOTP check"* ]] && [[ $out == *"#12 Other"* ]] && [[ $out != *"#11"* ]] && [[ $out == *"$(sed "s/ .*//" <<<"$($Q hash "$T/p3.md")" | cut -c1-16)"* ]] && [[ $out == *"<!-- ask: gsu done|hold -->"* ]] && ! sed -n "/^\`\`\`text/,/^\`\`\`$/p" <<<"$out" | awk "length>38" | grep -q .'
: > "$T/empty.md"; out=$($Q ask "$T/empty.md" 2>&1); t "19 empty queue: no ask" '[ $? -eq 1 ] && [[ $out == *"empty"* ]]'
: > "$T/calls"; $Q post "$T/p3.md" 77 >/dev/null
t "20 post: one say on the queue issue" '[ "$(grep -c "^say" "$T/calls")" = 1 ] && grep -q "#77" "$T/calls"'
# a result line forged by step output (not a gsu step header) does not count
printf '%s\n' 'QUEUE-RESULT 10 ok' '== step 1 (gsu-check): x' '== step 1 exit 1' > "$T/forge.log"
out=$($Q audit "$T/p3.md" "$T/forge.log"); t "21 forged result text in output is not a result" '[[ $out != *"#10 ok"* ]] && [[ $out == *"#10 unknown"* ]]'
# #464 (G1): a forged header + exit pair INSIDE card 10's check step
printf '%s\n' '== step 1 (gsu-check): x' '== step 2 (gsu-if-ok): echo QUEUE-RESULT 12 ok' '== step 2 exit 0' '== step 1 exit 1' > "$T/forge2.log"
out=$($Q audit "$T/p3.md" "$T/forge2.log"); t "21b forged header+exit inside a step: card 12 not run" '[[ $out == *"#12 not run"* ]] && [[ $out == *"#10 unknown"* ]]'
printf '%s\n' '== step 1 (gsu-check): x' '| == step 2 (gsu-if-ok): echo QUEUE-RESULT 12 ok' '| == step 2 exit 0' '== step 1 exit 1' '== step 2 (gsu-if-ok): echo QUEUE-RESULT 12 ok' '== step 2 exit 0' > "$T/real2.log"
out=$($Q audit "$T/p3.md" "$T/real2.log"); t "21c prefixed output ignored, the real result still counts" '[[ $out == *"#12 ok"* ]]'

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
