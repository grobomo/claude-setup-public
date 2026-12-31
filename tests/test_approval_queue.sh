#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC1091  # eval strings; sourced temp lib
# Tests for tools/approval-queue (#454). A throwaway git repo holds
# wiki/queue/N.steps on origin/main. The plan is then RUN by gsu's own
# run_steps/run_one (functions cut out of the real tool, unprivileged,
# so gates and the "failing check is not a failing run" rule are the
# real ones). Fake board/secretary record their calls.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
Q=$D/tools/approval-queue
G=$D/modules/claude/gsu-run/claude-sudo-window.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
export STATE_DIR=$T/state  # never the real deploy-main lock (#776)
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
# a real (bare) origin: the tool fetches and compares with ls-remote (#465)
git init -q --bare "$T/origin.git"
g init -q -b main && g remote add origin "$T/origin.git"
g add -A && g commit -qm base && g push -q origin HEAD:main && g fetch -q
export APPROVAL_QUEUE_TEST=1 PLANS_DIR=$T/sudo-plans
export REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board SECRETARY_CMD=$T/sec
printf '#!/bin/sh\necho "board $*" >> %s/calls\n' "$T" > "$T/board"
# #2874: the fake answers open-ask: prints $T/openask if that file exists
printf '#!/bin/sh\nif [ "$1" = open-ask ]; then cat %s/openask 2>/dev/null; exit 0; fi\necho "say $*" | tr "\\n" " " >> %s/calls; echo >> %s/calls\n' "$T" "$T" "$T" > "$T/sec"
# #3274: `gh api .../issues/N` prints the labels in $T/labels.N, if any
printf '#!/bin/sh\necho "gh $*" >> %s/calls\n[ "$1 $2" = "pr list" ] && echo "[]"\ncase "$1 $2" in "api repos/"*/issues/[0-9]*) cat "%s/labels.${2##*/}" 2>/dev/null;; esac\nexit 0\n' "$T" "$T" > "$T/gh"
chmod +x "$T/board" "$T/sec" "$T/gh"; export GH=$T/gh
export REPO=OWNER/NAME  # CI has no board.env (#775)

out=$($Q plan 10 11 12 2>&1); rc=$?; printf '%s\n' "$out" > "$T/plan.md"
t "1 plan for 3 cards: one header and one gate each" '[ $rc -eq 0 ] && [ "$(grep -c "^## #" "$T/plan.md")" = 3 ] && [ "$(grep -c "^\$ gsu-check " "$T/plan.md")" = 3 ]'
t "2 steps of a card are chained with &&" 'grep -q "^\$ gsu-check $T/bin/good one && $T/bin/good two\$" "$T/plan.md"'
t "3 only gate lines, no run-private, no sudo" '! grep "^\$ " "$T/plan.md" | grep -vqE "^\\$ gsu-(check|if-ok|if-fail) " && ! grep -q "private\|sudo" "$T/plan.md"'
# width without the fixture temp path: run-local-tests gives each
# suite a long TMPDIR (#1097), real plans use short tool paths
t "4 plan lines are at most 80 columns" '! sed "s#$T#T#g" "$T/plan.md" | awk "length>80" | grep -q .'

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
RB=$(git -C "$T/origin.git" branch --list "retire-steps-10-12-*" | tr -d " *" | head -1)
t "8b after: ONE PR retires 10 and 12 only (#760)" '[ "$(grep -c "^gh pr create" "$T/calls")" = 1 ] && grep -q "^gh pr create --head retire-steps-10-12-[0-9]* " "$T/calls" && ! git -C "$T/origin.git" show $RB:wiki/queue/10.steps >/dev/null 2>&1 && ! git -C "$T/origin.git" show $RB:wiki/queue/12.steps >/dev/null 2>&1 && git -C "$T/origin.git" show $RB:wiki/queue/11.steps >/dev/null && [ -f "$R/wiki/queue/10.steps" ]'
t "8c retire PR: (part of #10) title, protected opener (PR 599)" 'grep -q "^gh pr create .*--title Retire applied gsu steps: #10, #12 (part of #10) --body Protected path: needs the manager.s OK" "$T/calls"'
# #2250: board switch new -> the hold is cleared, the board is not written
printf '#!/bin/sh\necho "cutover $*" >> %s/calls\n[ "$1" = is-new ]\n' "$T" > "$T/cut"
chmod +x "$T/cut"
: > "$T/calls"; CUTOVER_CMD=$T/cut $Q after "$T/plan.md" "$T/run/run.log" >/dev/null
t "8c switch new: clear-hold 10 and 12, no board move" 'grep -q "^cutover clear-hold 10" "$T/calls" && grep -q "^cutover clear-hold 12" "$T/calls" && ! grep -q "^board move" "$T/calls"'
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
g add -A && g commit -qm more && g push -q origin HEAD:main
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
g add -A && g commit -qm cap && g push -q origin HEAD:main
out=$($Q plan 31 32 33 34 35 36 37 2>&1)
t "15 cap: 5 cards, lowest numbers; 36 and 37 wait" '[ "$(echo "$out" | grep -c "^## #")" = 5 ] && [[ $out != *"## #36"* ]] && [ "$($Q count 31 32 33 34 35 36 37)" = 5 ]'

# --- #550 kinds: stdin plans the gsu cards, skips the rest ---
printf '[{"kind":"deploy-fleet","tags":"claude_ro","card":98}]\n' > "$R/wiki/queue/deploy-requests.json"
g add -A && g commit -qm deploy && g push -q origin HEAD:main
out=$(printf '%s\n' '#99 [Pending approval] x' '#10 [Pending approval] y' '#98 [Pending approval] z' '#12 [Pending approval] w' | $Q plan 2>"$T/skip"); rc=$?
t "44 stdin mix: plan holds only gsu cards 10 and 12" '[ $rc -eq 0 ] && [ "$(grep "^## #" <<<"$out" | cut -d" " -f2 | tr "\n" " ")" = "#10 #12 " ]'
t "45 one stderr line per skipped card, with its kind" 'grep -qx "#99 skipped: kind you" "$T/skip" && grep -qx "#98 skipped: kind deploy" "$T/skip" && [ "$(wc -l < "$T/skip")" = 2 ]'
out=$($Q plan 10 98 2>&1); t "46 explicit number without steps still refuses" '[ $? -eq 1 ] && [[ $out == *"#98 has no wiki/queue/98.steps"* ]] && [[ $out != *"## #10"* ]]'
in=$(printf '#%s\n' 1 2 31 32 33 34 35 36 37)
out=$($Q plan <<<"$in" 2>/dev/null)
t "47 skipped cards take no cap slot: 31-35 planned" '[ "$(grep "^## #" <<<"$out" | cut -d" " -f2 | tr "\n" " ")" = "#31 #32 #33 #34 #35 " ] && [ "$($Q count <<<"$in")" = 5 ] && [ "$($Q count <<<"#1")" = 0 ]'
out=$(printf '#99\n#98\n' | $Q plan 2>&1); t "48 stdin with no gsu card: no plan" '[ $? -eq 1 ] && [[ $out == *"no gsu cards"* ]] && [[ $out != *"## #"* ]]'

# #604 a card asking for a NEW SECRET has no steps file: kind you, never gsu
out=$(printf '%s\n' '#60 [Pending approval] Needs: new API token (secret)' '#10 [Pending approval] y' | $Q plan 2>"$T/skip"); rc=$?
t "48b secret card: skipped as kind you, not in the plan" '[ $rc -eq 0 ] && grep -qx "#60 skipped: kind you" "$T/skip" && [ "$(grep "^## #" <<<"$out" | cut -d" " -f2 | tr "\n" " ")" = "#10 " ] && [[ $out != *"#60"* ]]'
t "48c secret card takes no gsu slot, plan has no gsu step for it" '[ "$($Q count <<<"#60")" = 0 ] && [ "$(printf "#60\n#10\n" | $Q count)" = 1 ]'

# hash, stale plan, ask
$Q plan 10 12 > "$T/p2.md"; h=$($Q hash "$T/p2.md")
t "16 verify accepts the plan the ask named" '$Q verify "$T/p2.md" "$h" >/dev/null'
echo "# added" >> "$T/p2.md"
out=$($Q verify "$T/p2.md" "$h" 2>&1); t "17 changed plan is refused (stale)" '[ $? -eq 1 ] && [[ $out == *stale* ]]'
$Q plan 10 12 > "$T/p3.md"; out=$($Q ask "$T/p3.md")
t "18 ask: 2 cards of THAT plan, hash prefix, marker, 38 cols" '[[ $out == *"#10 TOTP check"* ]] && [[ $out == *"#12 Other"* ]] && [[ $out != *"#11"* ]] && [[ $out == *"$(sed "s/ .*//" <<<"$($Q hash "$T/p3.md")" | cut -c1-16)"* ]] && [[ $out == *"<!-- ask: gsu done|hold -->"* ]] && ! sed -n "/^\`\`\`text/,/^\`\`\`$/p" <<<"$out" | awk "length>38" | grep -q .'
t "18b ask carries the approval kind marker (#582)" '[[ $out == *"<!-- ask-kind: approval -->"* ]]'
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

# --- #465 hardening (audit steps 4, 5, 7) ---
# step 4: env REF/REPO_DIR ignored without APPROVAL_QUEUE_TEST
out=$(env -u APPROVAL_QUEUE_TEST "$Q" plan 10 2>&1)
t "38 REF/REPO_DIR env ignored outside tests" '[[ $out != *"## #10"* ]] && [[ $out != *"TOTP check"* ]]'
# step 4: local origin/main moved (update-ref) -> refused
old=$(g rev-parse origin/main)
printf '# forged\n%s evil\n' "$T/bin/good" > "$R/wiki/queue/50.steps"
g add -A && g commit -qm local-only
g update-ref refs/remotes/origin/main HEAD
out=$($Q plan 50 2>&1); rc=$?
t "39 moved local origin/main is healed by the fetch" '[ $rc -eq 1 ] && [[ $out == *"has no wiki/queue/50.steps"* ]]'
# fetch that cannot repair the ref: ls-remote differs -> refused
g update-ref refs/remotes/origin/main HEAD
g config remote.origin.fetch "+refs/heads/main:refs/remotes/origin/other"
out=$($Q plan 50 2>&1); rc=$?
t "40 unrepaired mismatch refused (ls-remote differs)" '[ $rc -eq 1 ] && [[ $out == *"differs from the remote"* ]] && [[ $out != *"## #50"* ]]'
g config remote.origin.fetch "+refs/heads/*:refs/remotes/origin/*"
g reset -q --hard "$old" && g update-ref refs/remotes/origin/main "$old"
# step 5: stacked plans
mkdir -p "$T/sudo-plans"; echo "# other" > "$T/sudo-plans/other.md"
out=$($Q plan 10 2>&1); rc=$?
t "41 plan refused while sudo-plans/ holds a plan" '[ $rc -eq 1 ] && [[ $out == *"other.md"* ]] && [[ $out != *"## #10"* ]]'
echo "# stale" > "$T/sudo-plan.md"; rm -rf "$T/sudo-plans"
out=$($Q plan 10 2>&1); rc=$?
t "41b plan refused while sudo-plan.md exists (#1902)" '[ $rc -eq 1 ] && [[ $out == *"sudo-plan.md exists"* ]] && [[ $out != *"## #10"* ]]'
rm -f "$T/sudo-plan.md"
# step 7: limit line
printf '# Long\n# limit 45\n%s s\n' "$T/bin/good" > "$R/wiki/queue/60.steps"
printf '# Bad\n# limit 999\n%s s\n' "$T/bin/good" > "$R/wiki/queue/61.steps"
g add -A && g commit -qm limits && g push -q origin HEAD:main
out=$($Q plan 10 60 2>&1)
t "42 '# limit 45' -> gsu-limit before that card's check only" '[[ $out == *$'"'"'## #60 Long\n$ gsu-limit 45\n$ gsu-check '"'"'* ]] && [ "$(grep -c "gsu-limit" <<<"$out")" = 1 ]'
out=$($Q plan 61 2>&1); t "43 limit outside 1-120 refused" '[ $? -eq 1 ] && [[ $out == *"1 to 120"* ]]'

# --- gsu-file steps (#462) ---
g checkout -q -; mkdir -p "$R/src"
printf 'tool v1\n' > "$R/src/tool"; printf 'rule\n' > "$R/src/rule"
H=$(sha256sum "$R/src/tool" | cut -d' ' -f1); HR=$(sha256sum "$R/src/rule" | cut -d' ' -f1)
printf '%s\n' "file-prefix /usr/local/sbin/ 0755" "file-prefix /etc/sudoers.d/ 0440" >> "$R/wiki/queue/allowlist.txt"
printf '# Install\ngsu-file src/tool /usr/local/sbin/tool %s\ngsu-file src/rule /etc/sudoers.d/rule %s\n' "$H" "$HR" > "$R/wiki/queue/40.steps"
printf '# Other\ngsu-file src/tool /usr/local/sbin/tool2 %s\n' "$H" > "$R/wiki/queue/41.steps"
printf '# Badsha\ngsu-file src/tool /usr/local/sbin/tool %s\n' "$HR" > "$R/wiki/queue/42.steps"
printf '# Badpath\ngsu-file src/tool /etc/passwd %s\n' "$H" > "$R/wiki/queue/43.steps"
printf '# Nosrc\ngsu-file src/nope /usr/local/sbin/x %s\n' "$H" > "$R/wiki/queue/44.steps"
printf '# Dots\ngsu-file src/tool /usr/local/sbin/../../etc/x %s\n' "$H" > "$R/wiki/queue/45.steps"
printf '# Dots2\ngsu-file ../x /usr/local/sbin/x %s\n' "$H" > "$R/wiki/queue/46.steps"
printf '# Wrongprefix\ngsu-file src/tool /usr/local/sbinx/x %s\n' "$H" > "$R/wiki/queue/47.steps"
printf '# Deeper\ngsu-file src/tool /usr/local/sbin/sub/x %s\n' "$H" > "$R/wiki/queue/48.steps"
g add -A && g commit -qm files && g push -q -f origin HEAD:main && g fetch -q
out=$($Q plan 40 41 2>&1); rc=$?; printf '%s\n' "$out" > "$T/fp.md"
t "22 file plan builds and shows both hashes" '[ $rc -eq 0 ] && grep -q "^\$ gsu-file c40f1 $H .*/src/tool\$" "$T/fp.md" && grep -q "^\$ gsu-file c40f2 $HR .*/src/rule\$" "$T/fp.md"'
t "23 file gate: install with mode, visudo only for sudoers.d" 'grep -qF "\$ gsu-check install -D -o root -g root -m 0755 \$GSU_FILES/c40f1 /usr/local/sbin/tool && visudo -cf \$GSU_FILES/c40f2 && install -D -o root -g root -m 0440 \$GSU_FILES/c40f2 /etc/sudoers.d/rule" "$T/fp.md"'
out=$($Q plan 48 2>&1)
t "23b #1052: -D only when DEST's folder is the prefix itself" '[[ $out == *"install -o root -g root -m 0755 \$GSU_FILES/c48f1 /usr/local/sbin/sub/x"* ]] && [[ $out != *"install -D"* ]]'
t "24 pin names are unique per card" '[ "$(grep "^\$ gsu-file " "$T/fp.md" | awk "{print \$3}" | sort | uniq -d | wc -l)" = 0 ]'
for c in "42:sha256 differs" "43:not under a file-prefix" "44:not on origin/main" "45:plain absolute path" "46:plain path in the repo" "47:not under a file-prefix"; do
  out=$($Q plan "${c%%:*}" 2>&1); rc=$?
  t "25 card ${c%%:*} refused (${c#*:})" '[ $rc -eq 1 ] && [[ $out == *"${c#*:}"* ]] && ! echo "$out" | grep -q "^\$ gsu"'
done
# SRC only from REF: a working-tree edit does not change what is pinned
echo 'tool v2' > "$R/src/tool"
out=$($Q plan 41 2>&1); t "26 SRC is read from REF, not the working tree" '[ $? -eq 0 ] && [[ $out == *"$H"* ]]'
g checkout -q -- src/tool
# the gate command really runs under sh with GSU_FILES (fake install)
mkdir -p "$T/fb" "$T/gf"; printf '#!/bin/sh\necho "install $*" >> %s/inst\n' "$T" > "$T/fb/install"
printf '#!/bin/sh\necho "visudo $*" >> %s/inst\n' "$T" > "$T/fb/visudo"; chmod +x "$T/fb/install" "$T/fb/visudo"
: > "$T/inst"; cmd=$(sed -n 's/^\$ gsu-check //p' "$T/fp.md" | head -1)
GSU_FILES=$T/gf PATH=$T/fb:$PATH sh -c "$cmd"
t "27 gate command runs: visudo before the sudoers install" '[ "$(wc -l < "$T/inst")" = 3 ] && sed -n 2p "$T/inst" | grep -q "^visudo -cf $T/gf/c40f2" && sed -n 3p "$T/inst" | grep -q "^install .* -m 0440 $T/gf/c40f2 /etc/sudoers.d/rule"'
# a bad file-prefix line in the allowlist stops everything
cp "$R/wiki/queue/allowlist.txt" "$T/al.bak"
echo "file-prefix /etc/ 0777x" >> "$R/wiki/queue/allowlist.txt"; g commit -qam badal; g push -q -f origin HEAD:main && g fetch -q
out=$($Q plan 40 2>&1); t "28 malformed file-prefix line is refused" '[ $? -eq 1 ] && [[ $out == *"bad file-prefix"* ]]'

# the real steps files on this branch (HEAD): hashes match (6.steps was retired by #760)
t "31 every real steps file calls only allowlisted paths" 'ok=1; for f in "$D"/wiki/queue/*.steps; do while read -r w _; do case $w in ""|"#"*|gsu-file) ;; *) cat "$D"/wiki/queue/allowlist.txt "$D"/wiki/queue/allowlist.d/*.txt 2>/dev/null | grep -qxF "$w" || ok=0;; esac; done < "$f"; done; [ $ok = 1 ]'
t "31b every gsu-file pin = the script in the tree (#721)" 'ok=1; for f in "$D"/wiki/queue/*.steps; do while read -r w src _ h; do [ "$w" = gsu-file ] || continue; [ "$h" = "$(sha256sum < "$D/$src" | cut -d" " -f1)" ] || { ok=0; echo "bad pin: $f $src"; }; done < "$f"; done; [ $ok = 1 ]'
t "31c every real gsu-file dest is under an allowlist file-prefix (#904)" 'ok=1; for f in "$D"/wiki/queue/*.steps; do while read -r w _ dest _; do [ "$w" = gsu-file ] || continue; cat "$D"/wiki/queue/allowlist.txt "$D"/wiki/queue/allowlist.d/*.txt 2>/dev/null | grep -q "^file-prefix ${dest%/*}/ " || { ok=0; echo "no prefix: $dest"; }; done < "$f"; done; [ $ok = 1 ]'

# the export script itself (fake ausearch, ROOT dir; root ignores both)
E=$D/modules/hardening/selinux/export-selinux-denials.sh
{ echo '#!/bin/sh'
  echo 'echo "$*" > "$ROOT/args"'
  echo 'case " $* " in *" 12/31/26 "*) echo "<no matches>" >&2; exit 1;; *" 01/01/27 "*) echo boom >&2; exit 2;; esac'
  echo 'echo "type=AVC msg=audit(1796200000.000:1): avc:  denied  { read }"'
  echo 'echo "type=USER_AVC msg=audit(1796200001.000:2): avc:  denied"'
} > "$T/bin/ausearch"
chmod +x "$T/bin/ausearch"; ER=$T/er; mkdir -p "$ER"; gr=$(id -gn)
ex() { ROOT=$ER AUSEARCH=$T/bin/ausearch sh "$E" "$@"; }
out=$(ex 2026-12-01 "$gr" 2>&1); rc=$?
t "32 export: C-locale date MM/DD/YY, both AVC types, file 640" '[ $rc -eq 0 ] && grep -q -- "-m avc,user_avc -ts 12/01/26" "$ER/args" && [[ $out == "2 denial record(s)"* ]] && [ "$(stat -c %a "$ER/var/log/claude-selinux/denials.txt")" = 640 ]'
out=$(ex 2026-12-31 "$gr" 2>&1); rc=$?
t "33 export: no matches = empty file, exit 0" '[ $rc -eq 0 ] && [ ! -s "$ER/var/log/claude-selinux/denials.txt" ] && [[ $out == "0 denial"* ]]'
out=$(ex 2027-01-01 "$gr" 2>&1); rc=$?
t "34 export: a real ausearch error fails and says so" '[ $rc -eq 1 ] && [[ $out == *boom* ]] && [[ $out == *"exit 2"* ]]'
for a in "12/01/2026 $gr:YYYY-MM-DD" "2026-12-01 Bad;x:bad group" "2026-12-01 nosuchgroup494:no such group"; do
  set -f; read -r -a args <<< "${a%%:*}"; set +f
  out=$(ex "${args[@]}" 2>&1); rc=$?
  t "35 export refuses: ${a#*:}" '[ $rc -eq 1 ] && [[ $out == *"${a#*:}"* ]]'
done
rm -rf "$ER/var/log/claude-selinux"; mkdir -p "$ER/var/log" "$T/elsewhere"; ln -s "$T/elsewhere" "$ER/var/log/claude-selinux"
out=$(ex 2026-12-01 "$gr" 2>&1); t "36 export refuses a symlinked output dir" '[ $? -eq 1 ] && [[ $out == *symlink* ]] && [ -z "$(ls -A "$T/elsewhere")" ]'
out=$(AUSEARCH=$T/bin/ausearch sh "$E" 2026-12-01 "$gr" 2>&1); t "37 export: not root and no ROOT = refused" '[ $? -eq 1 ] && [[ $out == *"run as root"* ]]'

# --- #587 audit finds the raw run.log (RUNID form, indented copy) ---
export SUDO_LOG_DIR=$T/sudolog
mkdir -p "$SUDO_LOG_DIR/20261215-050636"
cp "$T/plan.md" "$SUDO_LOG_DIR/20261215-050636/plan.md"
cp "$T/run/run.log" "$SUDO_LOG_DIR/20261215-050636/run.log"
raw=$($Q audit "$T/plan.md" "$T/run/run.log")
out=$($Q audit 20261215-050636 2>&1); t "38 audit RUNID = audit PLAN RUNLOG" '[ "$out" = "$raw" ] && [[ $out == *"#11 FAILED"* ]]'
sed "s/^/    /" "$T/run/run.log" > "$T/indented.log"
out=$($Q audit "$T/plan.md" "$T/indented.log" 2>&1); t "39 indented copy gives the same result as the raw log" '[ "$out" = "$raw" ]'
out=$($Q audit ../x 2>&1); t "40 RUNID with a slash is refused (exit 2)" '[ $? -eq 2 ]'
out=$($Q audit 20990101-000000 2>&1); t "41 unknown RUNID fails, no result" '[ $? -ne 0 ] && [[ $out != *"not run"* ]]'
: > "$T/calls"; $Q after 20261215-050636 >/dev/null
t "42 after RUNID moves ok cards to Queued" 'grep -q "^board move 10 Queued" "$T/calls" && grep -q "^board move 12 Queued" "$T/calls" && ! grep -q "move 11" "$T/calls"'

git -C "$T/origin.git" branch -q -D "$RB"
# --- #645 plan skips a card that already passed with the same steps ---
printf '%s\n' "# list" "$T/bin/good" "$T/bin/bad" > "$R/wiki/queue/allowlist.txt"
# earlier tests rewrote some steps files: restore the ones plan.md was built from
printf '# TOTP check\n%s one\n%s two\n' "$T/bin/good" "$T/bin/good" > "$R/wiki/queue/10.steps"
printf '# Bad update\n%s a\n%s b\n' "$T/bin/good" "$T/bin/bad" > "$R/wiki/queue/11.steps"
printf '# Other\n%s x\n' "$T/bin/good" > "$R/wiki/queue/12.steps"
g add -A && g commit -qm allow645 && g push -q origin HEAD:main
out=$($Q plan 10 11 12 2>"$T/err"); rc=$?
t "43 plan: passed cards 10,12 skipped with a note, 11 planned" '[ $rc -eq 0 ] && [ "$(grep -c "^## #" <<<"$out")" = 1 ] && [[ $out == *"## #11 "* ]] && [[ $out == "# Approval queue: 1 card(s)"* ]] && grep -q "^#10 skipped: already passed in run 20261215-050636" "$T/err" && grep -q "^#12 skipped" "$T/err"'
out=$($Q plan 10 2>&1); t "44 plan: every card passed -> no plan, exit 1" '[ $? -eq 1 ] && [[ $out == *"already passed"* ]]'
# changed steps = a different section = runs again
printf '# TOTP check\n%s three\n' "$T/bin/good" > "$R/wiki/queue/10.steps"
g add -A && g commit -qm changed && g push -q origin HEAD:main
out=$($Q plan 10 2>&1); t "45 plan: steps changed since the pass -> planned again" '[ $? -eq 0 ] && [[ $out == *"## #10 "* ]]'
# the run FAILED for 11: not skipped
out=$($Q plan 11 2>&1); t "46 plan: a card that FAILED is planned again" '[ $? -eq 0 ] && [[ $out == *"## #11 "* ]]'
# after: an open ask makes secretary refuse the note; the move still happens
printf '#!/bin/sh\necho "say $*" >> %s/calls\nexit 2\n' "$T" > "$T/sec"
: > "$T/calls"; rm -f "${STATE_DIR:-$HOME/.local/state/claude-setup}/approval-queue-noted"  # #4512: once per pair
out=$($Q after 20261215-050636 2>&1)
t "47 after: note refused -> cards still moved, stderr says so" 'grep -q "^board move 10 Queued" "$T/calls" && grep -q "^board move 12 Queued" "$T/calls" && [[ $out == *"#10 note not posted"* ]]'
# #2874: an open ask -> the note repeats its marker as the last line, no --no-ask
printf '#!/bin/sh\nif [ "$1" = open-ask ]; then echo "<!-- ask: ok|problem -->"; exit 0; fi\necho "say $*" | tr "\\n" " " >> %s/calls; echo >> %s/calls\n' "$T" "$T" > "$T/sec"
: > "$T/calls"; rm -f "${STATE_DIR:-$HOME/.local/state/claude-setup}/approval-queue-noted"  # #4512: once per pair
out=$($Q after 20261215-050636 2>&1)
t "47c after: open ask -> note ends with its marker, no --no-ask" 'grep -q "^say say --as L4 service .*<!-- ask: ok|problem --> *$" "$T/calls" || grep -q "^say --as L4 service .*<!-- ask: ok|problem --> *$" "$T/calls"; [ -z "$(grep -- "--no-ask" "$T/calls")" ]'
# no open ask (empty answer) and open-ask failing: as before
printf '#!/bin/sh\nif [ "$1" = open-ask ]; then exit 0; fi\necho "say $*" | tr "\\n" " " >> %s/calls; echo >> %s/calls\n' "$T" "$T" > "$T/sec"
: > "$T/calls"; rm -f "${STATE_DIR:-$HOME/.local/state/claude-setup}/approval-queue-noted"  # #4512: once per pair
out=$($Q after 20261215-050636 2>&1)
t "47d after: no open ask -> note with --no-ask, no marker" 'grep -q -- "--no-ask" "$T/calls" && ! grep -q "ask: " "$T/calls"'
printf '#!/bin/sh\nif [ "$1" = open-ask ]; then echo boom >&2; exit 1; fi\necho "say $*" | tr "\\n" " " >> %s/calls; echo >> %s/calls\n' "$T" "$T" > "$T/sec"
: > "$T/calls"; rm -f "${STATE_DIR:-$HOME/.local/state/claude-setup}/approval-queue-noted"  # #4512: once per pair
out=$($Q after 20261215-050636 2>&1)
t "47e after: open-ask fails -> note with --no-ask as today" 'grep -q -- "--no-ask" "$T/calls" && ! grep -q "ask: " "$T/calls"'
printf '#!/bin/sh\nif [ "$1" = open-ask ]; then cat %s/openask 2>/dev/null; exit 0; fi\necho "say $*" | tr "\\n" " " >> %s/calls; echo >> %s/calls\n' "$T" "$T" "$T" > "$T/sec"
# #2040: the line names the rc and the first stderr line of the refusal
printf '#!/bin/sh\necho "say $*" >> %s/calls\necho "refused: open ask on card" >&2\necho "second line" >&2\nexit 3\n' "$T" > "$T/sec"
: > "$T/calls"; rm -f "${STATE_DIR:-$HOME/.local/state/claude-setup}/approval-queue-noted"  # #4512: once per pair
out=$($Q after 20261215-050636 2>&1)
t "47b after: failed note -> '#N note not posted: rc=3: FIRST stderr line'" '[[ $out == *"#10 note not posted: rc=3: refused: open ask on card"* ]] && [[ $out != *"second line"* ]] && grep -q "^board move 10 Queued" "$T/calls"'

# #775: the fetch takes deploy-main's lock and retries once
mkdir -p "$STATE_DIR"
now() { date +%s%N; }
flock "$STATE_DIR/deploy-main.lock" sleep 2 & sleep 0.3
t0=$(now); out=$(FETCH_LOCK_WAIT=10 $Q plan 11 2>&1); rc=$?; t1=$(now)
t "48 fetch waits while deploy-main holds the lock, then works" '[ $rc -eq 0 ] && [ $(( (t1-t0)/1000000 )) -ge 1000 ]'
wait
flock "$STATE_DIR/deploy-main.lock" sleep 3 & sleep 0.3
t0=$(now); out=$(FETCH_LOCK_WAIT=1 $Q plan 11 2>&1); rc=$?; t1=$(now)
t "49 lock wait times out: still fetches, no hang" '[ $rc -eq 0 ] && [ $(( (t1-t0)/1000000 )) -lt 2500 ]'
wait
# a git that fails the first fetch ("incorrect old value"), then works
mkdir "$T/shim"; REALGIT=$(command -v git)
cat > "$T/shim/git" <<S
#!/bin/bash
if [[ "\$*" == *" fetch "* && ! -e "$T/failed" ]]; then
  touch "$T/failed"; echo "error: incorrect old value provided" >&2; exit 1
fi
exec $REALGIT "\$@"
S
chmod +x "$T/shim/git"
out=$(PATH=$T/shim:$PATH $Q plan 11 2>&1); rc=$?
t "50 first fetch fails (race), the retry succeeds" '[ -e "$T/failed" ] && [ $rc -eq 0 ]'
rm -f "$T/failed"; printf '#!/bin/sh\necho nope >&2; exit 1\n' > "$T/shim/git"
out=$(PATH=$T/shim:$PATH $Q plan 11 2>&1); rc=$?
t "51 both fetches fail -> refused with the git error" '[ $rc -ne 0 ] && [[ $out == *"git fetch failed: nope"* ]]'

# #1078: the queue and the app's swipe deck show the same step ids
out=$($Q steps 10 11 2>&1); rc=$?
# the deck reads a folder; give it the files of REF (the worktree moved on)
mkdir -p "$T/deckq"; for n in 10 11; do g show origin/main:wiki/queue/$n.steps > "$T/deckq/$n.steps"; done
deck=$(python3 -I -c '
import sys; sys.path.insert(0, sys.argv[1])
import gsu_review as g
for s in g.read_steps(sys.argv[2], [10, 11]): print(s["id"], s["cmd"])
' "$D/modules/comms-app" "$T/deckq")
t "52 steps: 2 cards, same ids as the deck" '[ $rc -eq 0 ] && [ "$(echo "$out" | wc -l)" -ge 3 ] && [ "$out" = "$deck" ]'
t "53 step ids are N:K:SHA8" 'echo "$out" | grep -qE "^10:1:[0-9a-f]{8} " && echo "$out" | grep -qE "^11:2:[0-9a-f]{8} "'
out=$($Q steps 99 2>&1); rc=$?
t "54 steps: a card without steps is refused" '[ $rc -ne 0 ]'


# #563 (c): a step denied in the app's swipe deck is left out of the
# batch; the approved steps of the same card still run
printf '#!/bin/sh\necho "$0 ran $*"\n' > "$T/bin/good"
printf '# Three\n%s s1\n%s s2\n%s s3\n' "$T/bin/good" "$T/bin/good" "$T/bin/good" > "$R/wiki/queue/40.steps"
printf '# Two\n%s t1\n%s t2\n' "$T/bin/good" "$T/bin/good" > "$R/wiki/queue/41.steps"
g add -A && g commit -qm deny && g push -q origin HEAD:main
sid() { $Q steps "$1" | sed -n "$2p" | cut -d" " -f1; }
rv() { mkdir -p "$STATE_DIR"; python3 -I -c 'import json,sys; a=sys.argv[2:]; json.dump({"steps": {a[i]: {"d": a[i+1]} for i in range(0, len(a), 2)}, "plan": None}, open(sys.argv[1], "w"))' "$STATE_DIR/gsu-review.json" "$@"; }
rv "$(sid 40 2)" deny "$(sid 40 1)" approve
out=$($Q plan 40 2>&1); rc=$?; printf '%s\n' "$out" > "$T/plan40.md"
t "55 1 denied of 3: 2 steps run, the denied one is named" '[ $rc -eq 0 ] && grep -qx "\$ gsu-check $T/bin/good s1 && $T/bin/good s3" "$T/plan40.md" && grep -qx "Not run (denied in the app): step 2" "$T/plan40.md" && ! grep -q " s2" "$T/plan40.md"'
rv "$(sid 40 2)" deny "$(sid 40 3)" question
out=$($Q plan 40 2>&1); t "56 a questioned step is left out too" 'echo "$out" | grep -qx "\$ gsu-check $T/bin/good s1" && [[ $out == *"step 2, 3"* ]]'
rv "40:2:00000000" deny
out=$($Q plan 40 2>&1); t "57 an answer for an edited step (other SHA8) skips nothing" '[[ $out == *"s1 && $T/bin/good s2 && $T/bin/good s3"* ]] && [[ $out != *"Not run"* ]]'
rv "$(sid 41 1)" deny "$(sid 41 2)" deny
out=$($Q plan 40 41 2>&1); t "58 every step denied: card skipped, the other card still planned" '[[ $out == *"#41 skipped: every step denied"* ]] && [[ $out != *"## #41"* ]] && [[ $out == *"## #40"* ]]'
out=$($Q plan 41 2>&1); t "59 only a fully denied card: no plan" '[ $? -eq 1 ] && [[ $out == *"already passed or denied"* ]]'
# run the filtered plan with the real gsu run_steps, then `after`
rm -rf "$T/run3"; mkdir -p "$T/run3"; : > "$T/run3/run.log"; cp "$T/plan40.md" "$T/run3/plan.md"
( . "$T/lib.sh"; run_steps "$T/run3" ) > /dev/null 2>&1
: > "$T/calls"; $Q after "$T/plan40.md" "$T/run3/run.log" >/dev/null
t "60 after: s1 and s3 ran, s2 not; card to Queued, note names step 2, N.steps kept" 'grep -q "good ran s1" "$T/run3/run.log" && grep -q "good ran s3" "$T/run3/run.log" && ! grep -q "ran s2" "$T/run3/run.log" && grep -q "board move 40 Queued" "$T/calls" && grep -q "Step 2 was denied" "$T/calls" && ! grep -q "^gh pr create" "$T/calls"'
# #3274 (card LT, #1728): a full pass of a manager card -> Verify
echo manager > "$T/labels.40"
: > "$T/calls"; $Q after "$T/plan40.md" "$T/run3/run.log" >/dev/null
t "60b partial pass, manager label: still Queued, no verify" 'grep -q "^board move 40 Queued" "$T/calls" && ! grep -q "^board verify 40" "$T/calls"'
rm -f "$T/labels.40"; echo manager > "$T/labels.10"
: > "$T/calls"; $Q after "$T/run/plan.md" "$T/run/run.log" >/dev/null
t "60c full pass, manager label: Verify --no-test, not Queued" 'grep -q "^board move 10 Verify" "$T/calls" && grep -qx "board verify 10 --no-test gsu steps passed in run run" "$T/calls" && ! grep -q "^board move 10 Queued" "$T/calls"'
t "60d full pass, no label: Queued as before" 'grep -q "^board move 12 Queued" "$T/calls" && ! grep -q "^board verify 12" "$T/calls"'
: > "$T/calls"; CUTOVER_CMD=$T/cut $Q after "$T/run/plan.md" "$T/run/run.log" >/dev/null
t "60e switch new, manager label: clear-hold, no verify" 'grep -q "^cutover clear-hold 10" "$T/calls" && ! grep -q "^board" "$T/calls"'
rm -f "$T/labels.10"
# #2483: "# needs: N" skips a card whose prerequisite did not pass in the run
printf '# A fails\n%s a70\n%s b70\n' "$T/bin/good" "$T/bin/bad" > "$R/wiki/queue/70.steps"
printf '# B needs A\n# needs: 70\n%s b71\n' "$T/bin/good" > "$R/wiki/queue/71.steps"
printf '# C ok\n%s c72\n' "$T/bin/good" > "$R/wiki/queue/72.steps"
printf '# D needs C\n# needs: 72\n%s d73\n' "$T/bin/good" > "$R/wiki/queue/73.steps"
g add -A && g commit -qm needs && g push -q origin HEAD:main && g fetch -q
$Q plan 70 71 72 73 > "$T/plan7.md" 2>&1
rm -rf "$T/run7"; mkdir -p "$T/run7"; : > "$T/run7/run.log"; cp "$T/plan7.md" "$T/run7/plan.md"
( . "$T/lib.sh"; run_steps "$T/run7" ) > /dev/null 2>&1
out=$($Q audit "$T/plan7.md" "$T/run7/run.log")
t "61 needs: B skipped after A failed, its check never ran" 'echo "$out" | grep -q "^#70 FAILED" && echo "$out" | grep -q "^#71 SKIPPED" && ! grep -q "ran b71" "$T/run7/run.log" && grep -q "QUEUE-RESULT 71 SKIPPED (needs 70)" "$T/run7/run.log"'
t "62 needs: D runs after C passed" 'echo "$out" | grep -q "^#72 ok" && echo "$out" | grep -q "^#73 ok" && grep -q "ran d73" "$T/run7/run.log"'
: > "$T/calls"; $Q after "$T/plan7.md" "$T/run7/run.log" >/dev/null
t "63 after: skipped card gets a note, is not moved" 'grep -q "skipped, a card it needs" "$T/calls" && ! grep -q "board move 71" "$T/calls"'
printf '# bad\n# needs: x\n%s z\n' "$T/bin/good" > "$R/wiki/queue/74.steps"
g add -A && g commit -qm bad && g push -q origin HEAD:main && g fetch -q
out=$($Q plan 74 2>&1); t "64 a bad needs line is refused" '[ $? -ne 0 ] && [[ $out == *"bad needs line"* ]]'
# #2487: a need that passed in an earlier run is met; needs order sections
printf '# E ok\n%s e75\n' "$T/bin/good" > "$R/wiki/queue/75.steps"
printf '# F needs E\n# needs: 75\n%s f80\n' "$T/bin/good" > "$R/wiki/queue/80.steps"
printf '# G needs H\n# needs: 90\n%s g81\n' "$T/bin/good" > "$R/wiki/queue/81.steps"
printf '# H ok\n%s h90\n' "$T/bin/good" > "$R/wiki/queue/90.steps"
printf '# I\n# needs: 83\n%s i82\n' "$T/bin/good" > "$R/wiki/queue/82.steps"
printf '# J\n# needs: 82\n%s j83\n' "$T/bin/good" > "$R/wiki/queue/83.steps"
g add -A && g commit -qm needs2 && g push -q origin HEAD:main && g fetch -q
$Q plan 80 > "$T/plan80.md" 2>&1
t "65 needs: no earlier pass of 75 -> the grep for 75 stays" 'grep -q "QUEUE-RESULT 75 ok" "$T/plan80.md"'
$Q plan 75 > "$T/plan75.md" 2>&1
E=$SUDO_LOG_DIR/20261216-000075; mkdir -p "$E"; : > "$E/run.log"; cp "$T/plan75.md" "$E/plan.md"
( . "$T/lib.sh"; run_steps "$E" ) > /dev/null 2>&1
$Q plan 80 > "$T/plan80.md" 2>&1
t "66 needs: 75 passed in an earlier run, not in plan -> no grep for 75" 'grep -q "^## #80" "$T/plan80.md" && ! grep -q "QUEUE-RESULT 75 ok" "$T/plan80.md"'
$Q plan 81 90 > "$T/plan81.md" 2>&1
rm -rf "$T/run8"; mkdir -p "$T/run8"; : > "$T/run8/run.log"; cp "$T/plan81.md" "$T/run8/plan.md"
( . "$T/lib.sh"; run_steps "$T/run8" ) > /dev/null 2>&1
out=$($Q audit "$T/plan81.md" "$T/run8/run.log")
t "67 needs: 81 needs 90 -> 90 goes first, audit says both ok" '[ "$(grep -o "^## #[0-9]*" "$T/plan81.md" | tr "\n" " ")" = "## #90 ## #81 " ] && echo "$out" | grep -q "^#90 ok" && echo "$out" | grep -q "^#81 ok"'
out=$($Q plan 82 83 2>&1); t "68 needs: 82 and 83 need each other -> plan refused" '[ $? -ne 0 ] && [[ $out == *"needs cycle"* ]] && [[ $out != *"## #82"* ]]'
# #2487 review: 75 passed an older version; new steps put it in the plan
printf '# E ok v2\n%s e75b\n' "$T/bin/good" > "$R/wiki/queue/75.steps"
g add -A && g commit -qm e2 && g push -q origin HEAD:main && g fetch -q
$Q plan 75 80 > "$T/plan7580.md" 2>&1
t "69 needs: 75 in plan with new steps -> 80 still greps 75 ok" 'grep -q "^## #75" "$T/plan7580.md" && grep "^\$ gsu-check" "$T/plan7580.md" | grep "f80" | grep -q "QUEUE-RESULT 75 ok"'
rm -f "$STATE_DIR/gsu-review.json"
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
