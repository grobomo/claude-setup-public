#!/usr/bin/env bash
# Tests #4777: session facts QA watch says when write-qa-notes posts a
# clean due note, asks a hand note only for alerted cards, and names a
# stale write-qa-notes instead of asking for a note.
# Usage: bash tests/test_session_facts_qa_auto_note.sh
. "$(dirname "$0")/lib/hermetic-header.sh"
export SESSION_HEADLESS=0
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
H=$ROOT/modules/claude/continuous-work/show-session-facts.sh
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir -p "$T/p" "$T/st"
cat > "$T/board" <<'B'
#!/bin/sh
[ "$1" = qa-due ] || exit 0
echo "#101 QA note due (24 h in): a"
echo "#102 QA note due (48 h in): b"
echo "#103 QA due 2026-12-31 12:00 CST: c"
B
chmod +x "$T/board"
NOW=1800000000
facts() { QA_NOW=$NOW BOARD_CMD=$T/board PACE_CMD='' MEMHOGS_CMD='' FLEET_BUSY_CMD='' PLANNER_FACTS='' SECRETARY_CMD='' GROUP_STATUS_CMD='' AFTER_DEPLOY_CMD='' STATE_DIR=$T/st HOME=$T PROJECT_DIR=$T/p SYSTEMCTL_CMD=true sh "$H" </dev/null 2>&1; }
echo $((NOW - 600)) > "$T/st/write-qa-notes.last"
echo '{"102":["bug:9"],"units":[]}' > "$T/st/write-qa-notes.alerted.json"
out=$(facts)
# shellcheck disable=SC2034 # read inside check eval
next=$(date -d @$((NOW - 600 + 3300)) +%H:%M)
check "no hand-write instruction" '[[ $out != *"write a short status"* && $out != *"board qa-note N"* ]]'
check "clean card names the next auto run" '[[ $out == *"posts by itself at about $next (tools/write-qa-notes, next run): #101"* ]]'
check "alerted card asks the manager" '[[ $out == *"needs the manager: #102: bug:9 (alerted)"* ]]'
check "clean card gets no hand line" '[[ $out != *"needs the manager: #101"* ]]'
check "alerted card not in the auto list" '[[ $out != *"next run): #101 #102"* ]]'
check "watch-over card is not a note card" '[[ $out != *"#103 (alerted)"* && $out != *"next run): #101 #103"* ]]'
echo '{}' > "$T/st/write-qa-notes.alerted.json"
out=$(facts)
check "no alerted card: no hand line" '[[ $out != *"needs the manager"* ]]'
echo $((NOW - 3 * 3600)) > "$T/st/write-qa-notes.last"
out=$(facts)
check "stale last run named as the fault" '[[ $out == *"write-qa-notes stale since $(date -d @$((NOW - 10800)) +%H:%M)"* && $out != *"posts by itself"* ]]'
rm "$T/st/write-qa-notes.last"
out=$(facts)
check "never run: stale since never" '[[ $out == *"write-qa-notes stale since never"* ]]'
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
