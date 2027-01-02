#!/bin/sh
# Tests for checks/check-job-results.py (#2870): fake --json output.
# Usage: sh modules/monitoring/health-checks/tests/test_check_job_results.sh
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
S=${CHECK:-$D/checks/check-job-results.py}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
printf '#!/bin/sh\ncat "%s/j.json"\n' "$T" > "$T/lister"
chmod +x "$T/lister"
export JOBS_JSON_CMD=$T/lister JOBS_NOW=100000
export JOBS_STATE=$T/state.json
fails=0
t() { # name want_rc want_text
    set +e; out=$(python3 -I "$S" 2>&1); rc=$?; set -e
    if [ "$rc" = "$2" ] && printf %s "$out" | grep -q -- "$3"; then echo "ok   $1"
    else echo "FAIL $1 (rc=$rc): $out"; fails=$((fails+1)); fi
}
J() { [ -n "${KEEPSTATE:-}" ] || rm -f "$T/state.json"; echo "{\"jobs\":[$1]}" > "$T/j.json"; }
J '{"job":"a","history":[{"at":1,"ok":true}],"gaps":[]},{"job":"b","history":[]}'
t "1 all ok" 0 "^ok: 2 jobs checked"
J '{"job":"a","history":[{"at":1,"ok":true},{"at":2,"ok":false,"result":"exit-code"}],"gaps":[]}'
t "2 newest run failed names job" 1 "^a failed (exit-code)"
J '{"job":"a","history":[{"at":1,"ok":false},{"at":2,"ok":true}],"gaps":[]}'
t "3 old failure, newest ok" 0 "^ok: 1 jobs"
J '{"job":"a","history":[],"gaps":[95000]}'
t "4 gap in last 3h names job" 1 "^a missed 1 due"
J '{"job":"a","history":[],"gaps":[80000]}'
t "5 old gap ignored" 0 "^ok:"
J '{"job":"w","history":[{"at":1,"ok":true,"jobs":[{"name":"usage","result":"failed","exit":2}]}],"gaps":[]}'
t "6 jobs entry failed names it" 1 "^w/usage failed"
J '{"job":"w","history":[{"at":1,"ok":true,"jobs":[{"name":"usage","result":"running"},{"name":"x","result":"ok"}]}],"gaps":[]}'
t "7 running entry passes" 0 "^ok: 3 jobs"
J '{"job":"w","history":[{"at":1,"ok":true,"jobs":[{"name":"usage","result":"failed"}]},{"at":2,"ok":true,"jobs":[{"name":"usage","result":"ok"}]}],"gaps":[]}'
t "8 entry fixed by later run" 0 "^ok:"
J '{"job":"a","history":[{"at":2,"ok":false}],"gaps":[]},{"job":"b","history":[],"gaps":[99000]}'
t "9 two bad: both named" 1 "b missed"
rm -f "$T/state.json"; KEEPSTATE=1
J '{"job":"d","history":[{"at":10,"ok":false,"result":"timeout"}],"gaps":[]},{"job":"o","history":[{"at":11,"ok":true}],"gaps":[]}'
t "11 05:10 fail seen" 1 "^d failed"
J '{"job":"d","history":[],"gaps":[]},{"job":"o","history":[{"at":12,"ok":true}],"gaps":[]}'
t "12 fail aged out, others ran: stays FAIL" 1 "d failed, no newer"
J '{"job":"o","history":[{"at":13,"ok":true}],"gaps":[]}'
t "13 job vanished from list: stays FAIL" 1 "d failed, no newer"
J '{"job":"d","history":[{"at":20,"ok":true}],"gaps":[]}'
t "14 newer passing run clears" 0 "^ok:"
t "15 stays cleared" 0 "^ok:"
KEEPSTATE=; echo "not json" > "$T/j.json"
t "10 bad input fails" 1 "cannot read"
[ "$fails" = 0 ]
