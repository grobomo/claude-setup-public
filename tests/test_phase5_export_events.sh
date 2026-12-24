#!/bin/bash
# Tests for tools/phase5-export-events hub defaults (#2255).
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
f=0
chk() { if [ "$2" = ok ]; then echo "ok $1"; else echo "FAIL $1"; f=1; fi; }
run() { local e=(); while [[ "${1:-}" == *=* ]]; do e+=("$1"); shift; done; env -i PATH="$PATH" HOME="$T" PHASE5_EVENTS="$T/o" STATE_DIR="$T" "${e[@]}" tools/phase5-export-events "$@" >"$T/out" 2>"$T/err"; }
run HUB_TOKEN_FILE="$T/none"; rc=$?
[ $rc -ne 0 ] && [ "$(wc -l <"$T/err")" = 1 ] && ! grep -q Traceback "$T/err" && grep -q "token file" "$T/err" && chk no-token ok || { chk no-token bad; cat "$T/err"; }
echo abc123 >"$T/tok"
run HUB_TOKEN_FILE="$T/tok" HUB_SOCKET="$T/nosock"; rc=$?
[ $rc -ne 0 ] && [ "$(wc -l <"$T/err")" = 1 ] && ! grep -q Traceback "$T/err" && grep -q "hub socket" "$T/err" && chk no-socket ok || { chk no-socket bad; cat "$T/err"; }
echo '{"entries": []}' >"$T/j"
run --journal "$T/j" --log "$T/l" --db "$T/d" --moves "$T/m"; [ $? -eq 0 ] && chk journal ok || { chk journal bad; cat "$T/err"; }
grep -q 'start-clock-job" export-events' modules/clock/user-jobs-fast.d/phase5-export-events && grep -q 'claude-hub -c' modules/phase5/start-clock-job && chk unit-sg ok || chk unit-sg bad
exit $f
