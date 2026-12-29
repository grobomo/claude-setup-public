#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# #3485: '# needs-input: TEXT' in a steps file puts the card last in
# the plan and adds an ask line naming it. No such line: unchanged.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${Q:-$D/tools/approval-queue}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
export STATE_DIR=$T/state
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; echo "     out: ${out:-}"; fail=$((fail+1)); fi; }
R=$T/repo; mkdir -p "$R/wiki/queue" "$T/bin"
printf '#!/bin/sh\necho ran\n' > "$T/bin/good"; chmod +x "$T/bin/good"
printf '%s\n' "# list" "$T/bin/good" > "$R/wiki/queue/allowlist.txt"
printf '# Login\n# needs-input: paste a login code\n%s a\n' "$T/bin/good" > "$R/wiki/queue/30.steps"
printf '# Two\n%s a\n' "$T/bin/good" > "$R/wiki/queue/31.steps"
printf '# Three\n%s a\n' "$T/bin/good" > "$R/wiki/queue/32.steps"
g() { git -C "$R" -c user.name=t -c user.email=t@x "$@"; }
git init -q --bare "$T/origin.git"
g init -q -b main && g remote add origin "$T/origin.git"
g add -A && g commit -qm base && g push -q origin HEAD:main && g fetch -q
export APPROVAL_QUEUE_TEST=1 PLANS_DIR=$T/sudo-plans
export REPO_DIR=$R REF=origin/main BOARD_CMD=true SECRETARY_CMD=true GH=true
export REPO=OWNER/NAME
# #3815: the installed window script; one with the new kind first
printf 'case x in\n  gsu-ask-check) ;;\nesac\n' > "$T/win-new"
printf 'case x in\n  gsu-ask) ;;\nesac\n' > "$T/win-old"
export GSU_WINDOW_BIN=$T/win-new
$Q plan 30 31 32 > "$T/p" 2>/dev/null
out=$(grep '^## #' "$T/p" | tr '\n' ' ')
t "1 needs-input card is last" '[ "$(grep "^## #" "$T/p" | tail -1 | cut -d" " -f2)" = "#30" ]'
t "2 the others keep their order" '[ "$(grep "^## #" "$T/p" | head -2 | cut -d" " -f2 | tr "\n" " ")" = "#31 #32 " ]'
out=$($Q ask "$T/p" 2>&1)
t "3 ask names card and quotes TEXT" 'grep -qx "#30: the run will ask:" <<< "$out" && grep -qx "paste a login code" <<< "$out"'
t "4 ask lines fit 38 columns" '! grep -A3 "^#30: the run" <<< "$out" | awk "length>38{f=1} END{exit !f}"'
L="paste the long one time login code from the email we sent you"
printf '# Login\n# needs-input: %s\n%s a\n' "$L" "$T/bin/good" > "$R/wiki/queue/30.steps"
g add -A && g commit -qm long && g push -q origin HEAD:main && g fetch -q
$Q plan 30 > "$T/l" 2>/dev/null; out=$($Q ask "$T/l" 2>&1)
t "6 long TEXT: ask lines fit 38" 'grep -q "^#30: the run will ask:" <<< "$out" && ! grep -A4 "^#30: the run" <<< "$out" | awk "length>38{f=1} END{exit !f}"'
# #4104: 87-char TEXT, last word must survive, lines fit 38
L="paste the VPS target USER@HOST, the repo path on the VPS, then the deadman GitHub token"
printf '# Login\n# needs-input: %s\n%s a\n' "$L" "$T/bin/good" > "$R/wiki/queue/30.steps"
g add -A && g commit -qm l87 && g push -q origin HEAD:main && g fetch -q
$Q plan 30 > "$T/l" 2>/dev/null; out=$($Q ask "$T/l" 2>&1)
t "13 87-char TEXT: whole text, ends with token" '[ ${#L} = 87 ] && grep -q "GitHub token$" <<< "$out" && ! grep -A5 "^#30: the run" <<< "$out" | awk "length>38{f=1} END{exit !f}"'
printf '# Login\n# needs-input:\n%s a\n' "$T/bin/good" > "$R/wiki/queue/30.steps"
g add -A && g commit -qm empty && g push -q origin HEAD:main && g fetch -q
$Q plan 30 > "$T/e" 2>/dev/null; out=$($Q ask "$T/e" 2>&1)
t "7 empty TEXT keeps old two lines" 'grep -qx "#30: the run will ask for a" <<< "$out" && grep -qx "link and a pasted code." <<< "$out"'
$Q plan 31 32 > "$T/q" 2>/dev/null; out=$($Q ask "$T/q" 2>&1)
t "5 no needs-input: order kept, no line" '[ "$(grep "^## #" "$T/q" | cut -d" " -f2 | tr "\n" " ")" = "#31 #32 " ] && ! grep -q "pasted code" <<< "$out"'
# #3815: needs-input gate kind, and a hold while gsu lacks it
t "8 needs-input card gets gsu-ask-check" 'grep -q "^\$ gsu-ask-check $T/bin/good a" "$T/p"'
t "9 other cards keep gsu-check" '[ "$(grep -c "^\$ gsu-check " "$T/p")" = 2 ] && ! grep -q "^\$ gsu-ask-check" "$T/q"'
GSU_WINDOW_BIN=$T/win-old $Q plan 30 31 > "$T/h" 2>/dev/null
out=$(cat "$T/h")
t "10 old gsu script: Held line, card left out" 'grep -qx "Held: #30 until gsu update" "$T/h" && ! grep -q "^## #30" "$T/h" && grep -q "^## #31" "$T/h"'
out=$($Q ask "$T/h" 2>&1)
t "11 ask names the hold" 'grep -qx "#30 is held until the" <<< "$out"'
GSU_WINDOW_BIN=$T/none $Q plan 30 31 > "$T/h" 2>/dev/null
t "12 unreadable gsu script: held (fail closed)" 'grep -qx "Held: #30 until gsu update" "$T/h"'
echo "$pass passed, $fail failed"; [ $fail = 0 ]
