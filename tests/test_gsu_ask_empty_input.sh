#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck disable=SC2016  # eval strings
# #4658: an empty answer at a gsu ask step is SKIPPED (no input), not
# FAILED. Part A drives the window's ask_wanted on a pty (drive-pty.py,
# like the gsu tests); part B feeds approval-queue audit/after logs.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
W=${W:-$D/modules/claude/gsu-run/claude-sudo-window.sh}
Q=${Q:-$D/tools/approval-queue}
DRV="timeout 20 python3 $D/modules/claude/gsu-run/tests/drive-pty.py"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; echo "     out: ${out:-}"; fail=$((fail+1)); fi; }

# A: the real function from the window, run with fd 4 = the pty
{ echo 'say() { for t in "$@"; do echo "$t"; done; }'
  sed -n '/^ask_wanted() {$/,/^}$/p' "$W"
  echo 'exec 4<&0; if ask_wanted "$1" 3 gsu-ask-check "sh /x"; then'
  echo '  echo RUN-STEP; else echo NOT-RUN; fi'; } > "$T/aw.sh"
t "0 ask_wanted found in the window" 'grep -q "^ask_wanted()" "$T/aw.sh"'
mkdir "$T/a" "$T/b"; : > "$T/a/run.log"; : > "$T/b/run.log"
out=$($DRV "skip it." "" -- sh "$T/aw.sh" "$T/a" 2>&1)
t "1 one line says Enter skips it" '[[ "$out" == *"Enter alone: skip it."* ]]'
t "2 empty answer: step not run, SKIPPED shown" '[[ "$out" == *NOT-RUN* ]] && [[ "$out" == *"SKIPPED (no input)"* ]] && [[ "$out" != *FAILED* ]]'
t "3 run.log: closed step, exit skipped (no input)" 'grep -qx "== step 3 exit skipped (no input)" "$T/a/run.log"'
out=$($DRV "skip it." y -- sh "$T/aw.sh" "$T/b" 2>&1)
t "4 typed answer: the step runs, nothing logged yet" '[[ "$out" == *RUN-STEP* ]] && [ ! -s "$T/b/run.log" ]'
t "5 screen lines fit 38 columns" '! sed -n "/^ask_wanted()/,/^}/p" "$W" | grep -o "say .*" | tr "\"" "\n" | awk "length>38{f=1} END{exit !f}"'

# B: the queue reads the results
printf '%s\n' '# Approval queue' '## #30 Login' '$ gsu-ask-check sh /x' \
  '$ gsu-if-ok echo QUEUE-RESULT 30 ok' '$ gsu-if-fail echo QUEUE-RESULT 30 FAILED' \
  '## #31 Token' '$ gsu-ask-check sh /y' \
  '$ gsu-if-ok echo QUEUE-RESULT 31 ok' '$ gsu-if-fail echo QUEUE-RESULT 31 FAILED' > "$T/plan.md"
printf '%s\n' '== step 1 (gsu-ask-check): sh /x' '| no input: step skipped (Enter alone)' \
  '== step 1 exit skipped (no input)' '== step 2 skipped (check was skip): echo QUEUE-RESULT 30 ok' \
  '== step 3 skipped (check was skip): echo QUEUE-RESULT 30 FAILED' \
  '== step 4 (gsu-ask-check): sh /y' '== step 4 exit 1' \
  '== step 5 skipped (check was fail): echo QUEUE-RESULT 31 ok' \
  '== step 6 (gsu-if-fail): echo QUEUE-RESULT 31 FAILED' '| QUEUE-RESULT 31 FAILED' '== step 6 exit 0' > "$T/run.log"
printf '#!/bin/sh\necho "$@" >> %s/notes\n' "$T" > "$T/sec"; chmod +x "$T/sec"
export APPROVAL_QUEUE_TEST=1 STATE_DIR=$T/state REPO=OWNER/NAME BOARD_CMD=true GH=true
out=$($Q audit "$T/plan.md" "$T/run.log" 2>&1)
t "6 audit: empty answer = SKIPPED (no input)" 'grep -q "^#30 SKIPPED (no input)" <<< "$out"'
t "7 audit: a typed wrong value still FAILED" 'grep -q "^#31 FAILED" <<< "$out"'
out=$(SECRETARY_CMD=$T/sec $Q after "$T/plan.md" "$T/run.log" 2>&1)
t "8 after prints QUEUE-RESULT 30 SKIPPED (no input)" 'grep -qx "QUEUE-RESULT 30 SKIPPED (no input)" <<< "$out" && ! grep -q "#30 FAILED" <<< "$out"'
t "9 no note (ping) for the skipped card, one for the failed" '! grep -q "#30" "$T/notes" 2>/dev/null && grep -q "#31" "$T/notes"'
echo "passed $pass, failed $fail"; [ "$fail" -eq 0 ]
