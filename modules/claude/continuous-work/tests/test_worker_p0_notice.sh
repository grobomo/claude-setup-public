#!/bin/bash
# Tests for worker-p0-notice.py (#554): a notice is delivered once.
# shellcheck disable=SC2016,SC2034  # checks are eval strings; OUT and RC are read inside them
H=${H:-$(cd "$(dirname "$0")/.." && pwd)/worker-p0-notice.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then P=$((P+1)); else F=$((F+1)); echo "FAIL: $1"; fi; }
export STATE_DIR=$T
hook() { OUT=$(echo '{"tool_name":"Bash"}' | python3 -I "$H" 2>&1); RC=$?; }
hook
chk "H1 no notice: silent, exit 0" '[ -z "$OUT" ] && [ $RC = 0 ]'
echo '{"card":9,"p0":"9 1","text":"save your work"}' >"$T/p0-notice"
hook
chk "H2 notice: deny with the text as reason" 'python3 -I -c "import json,sys;d=json.loads(sys.argv[1])[\"hookSpecificOutput\"];assert d[\"permissionDecision\"]==\"deny\" and d[\"permissionDecisionReason\"]==\"save your work\" and d[\"hookEventName\"]==\"PreToolUse\"" "$OUT"'
chk "H3 notice file moved to .shown" '[ ! -e "$T/p0-notice" ] && [ -e "$T/p0-notice.shown" ] && [ $RC = 0 ]'
hook
chk "H4 second call: silent (once only)" '[ -z "$OUT" ]'
echo 'not json' >"$T/p0-notice"; hook
chk "H5 bad JSON: silent, exit 0" '[ -z "$OUT" ] && [ $RC = 0 ]'
echo '{"card":9}' >"$T/p0-notice"; hook
chk "H6 no text: silent" '[ -z "$OUT" ]'
rm -f "$T/p0-notice"; echo '{"text":"again"}' >"$T/p0-notice"; hook
chk "H7 a new notice is delivered again" '[[ $OUT == *again* ]]'
echo "worker_p0_notice: $P passed, $F failed"
[ $F = 0 ]
