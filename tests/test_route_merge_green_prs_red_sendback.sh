#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2154  # checks are eval strings
# #3809: the merge sweep sends a CI-red worker PR back to its worker:
# one comment per head naming the failing checks, last line the
# marker "<!-- manager: changes -->". Pending CI gets no send-back.
# shellcheck source=lib/merge-green-setup.sh
. "$(dirname "$0")/lib/merge-green-setup.sh"
export SWEEP_NO_RECHECK_S=0
M='<!-- manager: changes -->'
reset; ci failure; go
t "red: no merge, one comment" '! merged && [ "$(grep -c "^say " "$T/say.log")" = 1 ]'
t "red: names the failing check" 'grep -q "CI red at commit ${H:0:7}: tests=fail" "$T/say.log"'
t "red: marker is the last line" '[ "$(tail -n1 "$T/say.log")" = "$M" ]'
go
t "red, same head next tick: no second post" '[ "$(grep -c "^say " "$T/say.log")" = 1 ]'
reset; echo '[{"check_runs":[{"name":"tests","status":"in_progress","conclusion":null}]}]' >"$T/runs.json"; go
t "pending: no send-back marker" '! grep -qF "$M" "$T/say.log" 2>/dev/null'
t "pending: no CI-red comment" '! grep -q "CI red" "$T/say.log" 2>/dev/null'
t "pending: refused as not green" 'grep -q "tests=pending" <<<"$out"'
# a fail next to a pending check is still red: only the fail is named
reset; echo '[{"check_runs":[{"name":"a","status":"completed","conclusion":"failure"},{"name":"b","status":"queued","conclusion":null}]}]' >"$T/runs.json"; go
t "fail + pending: names only the fail" 'grep -q "CI red at commit ${H:0:7}: a=fail\." "$T/say.log" && [ "$(tail -n1 "$T/say.log")" = "$M" ]'
reset; ci success; go
t "green: merged, no marker" 'merged && ! grep -qF "$M" "$T/say.log" 2>/dev/null'
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
