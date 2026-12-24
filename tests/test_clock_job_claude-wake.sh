#!/bin/bash
# Test (#2701): claude-wake is retired in timers.tsv, so retired-units.d
# must list it and the installer disables the old unit.
D=$(cd "$(dirname "$0")/.." && pwd)
F=${F:-"$D/modules/claude/continuous-work/retired-units.d/claude-wake"}
TSV=$D/wiki/inventory/timers.tsv
P=0; X=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; X=$((X+1)); fi; }
chk "retired-units.d file exists" "[ -f '$F' ]"
chk "it has exactly one line" "[ \"\$(wc -l < '$F')\" = 1 ]"
chk "line is 'claude-wake clock 1728'" "[ \"\$(cat '$F')\" = 'claude-wake clock 1728' ]"
chk "timers.tsv marks claude-wake.timer retire" \
  "grep -Eq '^claude-wake\.timer[[:space:]]+retire[[:space:]]' '$TSV'"
echo "$P passed, $X failed"; [ "$X" = 0 ]
