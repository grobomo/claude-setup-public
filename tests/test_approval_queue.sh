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

# gsu-file steps (#462): SRC from REF only, sha must match, DEST
# directly under a file-prefix of the allowlist
export QUEUE_FILES=$T/qf
mkdir -p "$R/src"; printf '#!/bin/sh\necho v2\n' > "$R/src/tool.sh"
GOOD=$(sha256sum < "$R/src/tool.sh" | cut -d' ' -f1)
BAD=$(printf '%064d' 0)
printf 'file-prefix %s/sbin/ 0755\nfile-prefix /etc/sudoers.d/ 0440\n' "$T" >> "$R/wiki/queue/allowlist.txt"
fs() { printf '# %s\ngsu-file %s %s %s\n' "$2" "$3" "$4" "$5" > "$R/wiki/queue/$1.steps"; }
fs 40 "File ok" src/tool.sh "$T/sbin/tool" "$GOOD"
fs 41 "Bad sha" src/tool.sh "$T/sbin/tool" "$BAD"
fs 42 "Outside" src/tool.sh /usr/bin/tool "$GOOD"
fs 43 "Sub dir" src/tool.sh "$T/sbin/x/tool" "$GOOD"
fs 44 "Dotdot" src/tool.sh "$T/sbin/../tool" "$GOOD"
fs 45 "Not on REF" src/new.sh "$T/sbin/new" "$GOOD"
fs 46 "Sudoers" src/tool.sh /etc/sudoers.d/90-x "$GOOD"
fs 47 "Abs SRC" /etc/shadow "$T/sbin/tool" "$GOOD"
g add -A && g commit -qm files && g update-ref refs/remotes/origin/main HEAD
# new.sh exists in the work tree with the right bytes, but not on REF
cp "$R/src/tool.sh" "$R/src/new.sh"
out=$($Q plan 40 2>&1); rc=$?; printf '%s\n' "$out" > "$T/pf.md"
pin=$(grep '^\$ gsu-file ' "$T/pf.md")
t "22 gsu-file: pin line in gsu's own form, file = REF blob" '[ $rc -eq 0 ] && [ "$pin" = "\$ gsu-file q40-1 $GOOD $T/qf/$GOOD" ] && [ "$(sha256sum < "$T/qf/$GOOD" | cut -d" " -f1)" = "$GOOD" ]'
t "23 gsu-file: install step with the prefix mode, in the gate" 'grep -qxF "\$ gsu-check install -o root -g root -m 0755 \$GSU_FILES/q40-1 $T/sbin/tool" "$T/pf.md"'
for c in "41:sha256 of src/tool.sh" "42:not under a file-prefix" "43:not under a file-prefix" "44:not under a file-prefix" "45:not on origin/main" "47:repo path"; do
  out=$($Q plan "${c%%:*}" 2>&1); rc=$?
  t "24 card ${c%%:*} refused (${c#*:})" '[ $rc -eq 1 ] && [[ $out == *"${c#*:}"* ]] && ! echo "$out" | grep -q "^\$ gsu"'
done
out=$($Q plan 46 2>&1)
t "25 sudoers.d: visudo check first, mode 0440" '[[ $out == *"gsu-check visudo -cqf \$GSU_FILES/q46-1 && install -o root -g root -m 0440 \$GSU_FILES/q46-1 /etc/sudoers.d/90-x"* ]]'

# the real steps files on this repo's HEAD (the done-test): a gsu
# change on main without a matching steps file update fails here
unset REPO_DIR; export REF=HEAD
S=$(git -C "$D" cat-file blob HEAD:modules/claude/sudo-window/claude-sudo-window.sh | sha256sum | cut -d' ' -f1)
out=$(printf '#293 gsu v13\n#279 audit fix\n' | $Q plan 2>&1); rc=$?
t "26 real 279+293: one plan, both cards, both pins = main's sha" '[ $rc -eq 0 ] && [[ $out == *"## #279 "* ]] && [[ $out == *"## #293 "* ]] && [ "$(grep -c "^\$ gsu-file q[0-9]*-1 $S " <<<"$out")" = 2 ]' || echo "     (update wiki/queue/279.steps and 293.steps to sha $S)"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
