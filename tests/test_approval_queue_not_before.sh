#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# #3504: '# not-before: ISO-UTC' holds a card out of the plan until then.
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
printf '# Late\n# not-before: 2030-01-01T00:00:00Z\n%s a\n' "$T/bin/good" > "$R/wiki/queue/40.steps"
printf '# Plain\n%s a\n' "$T/bin/good" > "$R/wiki/queue/41.steps"
printf '# Bad\n# not-before: soon\n%s a\n' "$T/bin/good" > "$R/wiki/queue/42.steps"
printf '# Empty\n# not-before:\n%s a\n' "$T/bin/good" > "$R/wiki/queue/43.steps"
g() { git -C "$R" -c user.name=t -c user.email=t@x "$@"; }
git init -q --bare "$T/origin.git"
g init -q -b main && g remote add origin "$T/origin.git"
g add -A && g commit -qm base && g push -q origin HEAD:main && g fetch -q
export APPROVAL_QUEUE_TEST=1 PLANS_DIR=$T/sudo-plans
export REPO_DIR=$R REF=origin/main BOARD_CMD=true SECRETARY_CMD=true GH=true
export REPO=OWNER/NAME
cards() { grep '^## #' "$1" | cut -d' ' -f2 | tr '\n' ' '; }
NOT_BEFORE_NOW=2029-12-31T00:00:00Z $Q plan 40 41 > "$T/p" 2>/dev/null
out=$(cards "$T/p")
t "1 before the time: card left out" '[ "$out" = "#41 " ]'
out=$(NOT_BEFORE_NOW=2029-12-31T00:00:00Z $Q ask "$T/p" 2>&1)
t "2 ask names it held until, in CST" 'grep -qx "#40 is held until" <<< "$out" && grep -qx "2029-12-31 18:00 CST" <<< "$out"'
t "3 ask lines fit 38 columns" '! grep -A1 "^#40 is held" <<< "$out" | awk "length>38{f=1} END{exit !f}"'
NOT_BEFORE_NOW=2030-01-01T00:00:00Z $Q plan 40 41 > "$T/q" 2>/dev/null
out=$(cards "$T/q")
t "4 at/after the time: card planned" '[ "$out" = "#40 #41 " ]'
$Q plan 42 41 > "$T/r" 2>/dev/null; out=$(cards "$T/r")
t "5 bad date holds the card" '[ "$out" = "#41 " ] && grep -q "^Held: #42" "$T/r"'
$Q plan 43 41 > "$T/s" 2>/dev/null; out=$(cards "$T/s")
t "6 empty date holds the card" '[ "$out" = "#41 " ]'
out=$($Q ask "$T/r" 2>&1)
t "7 ask says bad date" 'grep -qx "date is bad." <<< "$out"'
$Q plan 41 > "$T/u" 2>/dev/null; out=$($Q ask "$T/u" 2>&1)
t "8 no line: planned as before, no held text" '[ "$(cards "$T/u")" = "#41 " ] && ! grep -q held <<< "$out"'
echo "$pass passed, $fail failed"; [ $fail = 0 ]
