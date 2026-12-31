#!/bin/bash
# Tests show-claude-statusline.py with sample status line JSON.
# shellcheck disable=SC2016,SC2034
S=$(cd "$(dirname "$0")/.." && pwd)/show-claude-statusline.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export CLAUDE_USAGE_CSV=$T/u.csv
export STATE_DIR=$T/none PLANNER_STATE_DIR=$T/none BOARD_CARDS_CACHE=$T/none/c.json
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
J='{"model":{"display_name":"Opus 5.5"},"rate_limits":{"five_hour":{"used_percentage":23.5,"resets_at":1},"seven_day":{"used_percentage":41.2,"resets_at":1738857600}}}'
out=$(echo "$J" | python3 -I "$S"); rc=$?
check "1 prints model, 5h and week" '[ $rc -eq 0 ] && [ "$out" = "Opus 5.5 | 5h 24% | week 41%" ]'
check "2 logs one CSV row" '[ "$(wc -l < "$T/u.csv")" -eq 1 ] && grep -q ",23.5,41.2,1738857600$" "$T/u.csv"'
out=$(echo "$J" | python3 -I "$S")
check "3 second call within 10 min: no new row" '[ "$(wc -l < "$T/u.csv")" -eq 1 ]'
sed -i 's/^[0-9]*/1000/' "$T/u.csv"; out=$(echo "$J" | python3 -I "$S")
check "4 after 10 min: new row" '[ "$(wc -l < "$T/u.csv")" -eq 2 ]'
rm "$T/u.csv"; out=$(echo '{"model":{"display_name":"Opus 5.5"}}' | python3 -I "$S"); rc=$?
check "5 no rate_limits (API user / first reply): ?, no row" '[ $rc -eq 0 ] && [ "$out" = "Opus 5.5 | 5h ? | week ?" ] && [ ! -e "$T/u.csv" ]'
out=$(echo 'not json' | python3 -I "$S"); rc=$?
check "6 bad input: still prints, exit 0" '[ $rc -eq 0 ] && [[ "$out" == "Claude | 5h ?"* ]]'
out=$(echo "$J" | CLAUDE_USAGE_CSV=/proc/nope/x.csv python3 -I "$S"); rc=$?
check "7 unwritable log: still prints, exit 0" '[ $rc -eq 0 ] && [[ "$out" == "Opus 5.5"* ]]'
E='{"model":{"display_name":"Opus 5.5"},"effort":{"level":"high"}}'
out=$(echo "$E" | python3 -I "$S"); rc=$?
check "8 effort.level: level only, shown last (#2773)" '[ $rc -eq 0 ] && [ "$out" = "Opus 5.5 | 5h ? | week ? | high" ]'
out=$(echo '{"effort":{"level":3}}' | python3 -I "$S"); rc=$?
check "9 effort not a string: left out" '[ $rc -eq 0 ] && [ "$out" = "Claude | 5h ? | week ?" ]'
out=$(echo '{"effort":"high"}' | python3 -I "$S"); rc=$?
check "10 effort not a dict: left out" '[ $rc -eq 0 ] && [ "$out" = "Claude | 5h ? | week ?" ]'
export STATE_DIR=$T/st CLAUDE_STATUS_NAME=mgr
echo "$E" | python3 -I "$S" >/dev/null
check "11 level written to status/NAME.effort (#2796)" 'grep -q "\"level\": \"high\"" "$T/st/status/mgr.effort"'
rm "$T/st/status/mgr.effort"; echo '{"effort":{"level":3}}' | python3 -I "$S" >/dev/null
check "12 non-string level: no file (#2796)" '[ ! -e "$T/st/status/mgr.effort" ]'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
