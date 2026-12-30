#!/bin/bash
# The console sign-in plan must hold each required part (#3965, pin of #1199).
# Usage: bash tests/test_console_sign_in_plan.sh [PLAN]
root=$(cd "$(dirname "$0")/.." && pwd)
p=${1:-$root/wiki/plans/console-session-sign-in.md}
[ -f "$p" ] || { echo "FAIL: no plan $p"; exit 1; }
rc=0
need() { grep -qiE -- "$2" "$p" && echo "ok   $1" || { echo "FAIL $1"; rc=1; }; }
need "Index line" '^<!-- Index: .+ -->'
need "Status: proposed" '^Status: proposed'
need "Options part" '^## Options$'
need "way: credential file typed by runner" 'credential file, typed by the runner'
need "way: live login view" 'customer signs in through a live login view'
need "way: scoped API token" 'scoped API token'
need "point: who can read the secret" 'who can read the secret'
need "point: MFA" '\| MFA '
need "point: deny list on sign-in page" 'deny list on the sign-in page'
need "point: deletion after time box" 'deletion after the time box'
need "point: secret test" '\| secret test '
need "step 3 file mounted read-only" 'step 3.*mounted read-only'
need "Choice with reason" '^## Choice$'
need "choice gives a reason" 'reasons?:'
need "Progress part" '^## Progress$'
for ph in 1 2 3 4 5; do need "Progress phase $ph" "^- Phase $ph,? "; done
need "Progress names the chain tests" "end-to-end survey chain test.*signed change after a signed survey"
need "Progress phase 3 names its merged test" "^- Phase 3,.*test_console_sign_in_secret\\.sh"
if grep -qE "^- Phase 3,.*(open, PR|: open)" "$p"; then echo "FAIL Progress phase 3 still says open"; rc=1; fi
need "Phases part" '^## Phases$'
need "phase has code change" 'sign-in step in the runner'
need "phase has tests" 'Tests?:'
grep -q $'[^\t -~]' "$p" && { echo "FAIL ASCII only"; rc=1; }
exit $rc
