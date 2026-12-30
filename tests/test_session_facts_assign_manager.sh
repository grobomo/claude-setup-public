#!/usr/bin/env bash
# Tests #4210: show-session-facts lists open assign-of-N cards labelled manager.
# Usage: bash tests/test_session_facts_assign_manager.sh
. "$(dirname "$0")/lib/hermetic-header.sh"
export SESSION_HEADLESS=0
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
H=$ROOT/modules/claude/continuous-work/show-session-facts.sh
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
facts() { BOARD_CARDS_CACHE=$1 PACE_CMD='' MEMHOGS_CMD='' FLEET_BUSY_CMD='' PLANNER_FACTS='' SECRETARY_CMD='' BOARD_CMD='' GROUP_STATUS_CMD='' AFTER_DEPLOY_CMD='' STATE_DIR=$T/st HOME=$T PROJECT_DIR=$T/p SYSTEMCTL_CMD=true sh "$H" </dev/null 2>&1; }
mkdir -p "$T/p"
cat > "$T/a.json" <<J
{"items":[
{"number":3771,"state":"OPEN","labels":["assign-of-1199","manager"]},
{"number":3772,"state":"OPEN","labels":["assign-of-1199","worker-ok"]},
{"number":3773,"state":"OPEN","labels":["manager"]},
{"number":3774,"state":"CLOSED","labels":["assign-of-1199","manager"]}]}
J
echo '{"items":[{"number":5,"state":"OPEN","labels":["assign-of-9","worker-ok"]}]}' > "$T/b.json"
out=$(facts "$T/a.json")
check "manager assign card shows relabel line" '[[ $out == *"assign card #3771 waits on manager: tools/route-act relabel 3771"* ]]'
check "worker-ok assign, plain manager and closed cards not shown" '[[ $(grep -c "assign card #" <<<"$out") = 1 ]]'
out=$(facts "$T/b.json")
check "no such card: no line" '[[ $out != *"assign card #"* ]]'
out=$(facts "$T/missing.json")
check "no cache file: no line, no error" '[[ $out != *"assign card #"* && $out != *Traceback* ]]'
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
