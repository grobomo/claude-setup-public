#!/usr/bin/env bash
# Tests #3401: show-session-facts prints "Decisions proposed: N (oldest NNNN)".
# Usage: bash tests/test_decisions_proposed_fact.sh
export SESSION_HEADLESS=0
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
H=$ROOT/modules/claude/continuous-work/show-session-facts.sh
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
facts() { PACE_CMD='' MEMHOGS_CMD='' FLEET_BUSY_CMD='' PLANNER_FACTS='' SECRETARY_CMD='' BOARD_CMD='' GROUP_STATUS_CMD='' STATE_DIR=$T/st HOME=$T PROJECT_DIR=$1 SYSTEMCTL_CMD=true sh "$H" </dev/null 2>&1; }
mkdir -p "$T/a/wiki/decisions" "$T/b/wiki/decisions" "$T/c"
d=$T/a/wiki/decisions
printf '# 0052: x\n\nStatus: proposed (needs yes)\n' > "$d/0052-x.md"
printf '# 0043: y\n\nStatus: proposed.\n' > "$d/0043-y.md"
printf '# 0060: z\n\nStatus: proposed\n' > "$d/0060-z.md"
printf '# 0001: w\n\nStatus: accepted\n\nWe once said proposed.\n' > "$d/0001-w.md"
out=$(facts "$T/a")
check "3 proposed, oldest 0043" '[[ $out == *"Decisions proposed: 3 (oldest 0043)"* ]]'
# #3426: Date-prefixed and bold Status lines count; mid-sentence does not.
printf '# 0005: d\n\nDate: 2026-12-01. Status: proposed\n' > "$d/0005-d.md"
printf '# 0007: b\n\nStatus: **proposed**\n' > "$d/0007-b.md"
printf '# 0009: m\n\nWe said that Status: proposed was wrong.\n' > "$d/0009-m.md"
out=$(facts "$T/a")
check "Date and bold lines counted, 0005 oldest, mid-sentence not" '[[ $out == *"Decisions proposed: 5 (oldest 0005)"* ]]'
printf '# 0002: v\n\nStatus: accepted\n' > "$T/b/wiki/decisions/0002-v.md"
out=$(facts "$T/b")
check "none proposed: 0" '[[ $out == *"Decisions proposed: 0"* && $out != *"oldest"* ]]'
out=$(facts "$T/c")
check "no decisions folder: no line, no error" '[[ $out != *"Decisions proposed"* ]]'
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
