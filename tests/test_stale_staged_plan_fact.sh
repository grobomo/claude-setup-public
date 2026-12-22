#!/usr/bin/env bash
# Tests #1902: show-session-facts warns about a staged sudo plan
# older than 24 h (gsu stacks it into the next batch).
# Usage: bash tests/test_stale_staged_plan_fact.sh
export SESSION_HEADLESS=0  # #1833: run the hook under a worker too
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
H=$ROOT/modules/claude/continuous-work/show-session-facts.sh
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
facts() { PACE_CMD='' MEMHOGS_CMD='' FLEET_BUSY_CMD='' STATE_DIR=$T/st HOME=$T PROJECT_DIR=$T/p SYSTEMCTL_CMD=true sh "$H" </dev/null 2>&1; }
mkdir -p "$T/st/sudo-plans" "$T/p"
echo x > "$T/st/sudo-plan.md"; echo x > "$T/st/sudo-plans/a.md"
out=$(facts)
check "fresh plans: no stale line" '[[ $out != *"stale staged plan"* ]]'
touch -d '50 hours ago' "$T/st/sudo-plan.md"
out=$(facts)
check "old sudo-plan.md: line with file and age" '[[ $out == *"stale staged plan: $T/st/sudo-plan.md, 50 h old"* ]]'
check "fresh sudo-plans/a.md not named" '[[ $out != *"a.md"* ]]'
touch -d '25 hours ago' "$T/st/sudo-plans/a.md"; rm "$T/st/sudo-plan.md"
out=$(facts)
check "old sudo-plans/*.md: line" '[[ $out == *"stale staged plan: $T/st/sudo-plans/a.md, 25 h old"* ]]'
rm "$T/st/sudo-plans/a.md"; out=$(facts)
check "no plans: no line, no error" '[[ $out != *"stale staged plan"* && $out != *"No such file"* ]]'
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
