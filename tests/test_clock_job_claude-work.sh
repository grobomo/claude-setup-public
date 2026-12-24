#!/bin/bash
# Test for the retired unit claude-work (#2702): its retired-units.d
# file has the one line, and timers.tsv marks claude-work.timer retire.
D=$(cd "$(dirname "$0")/.." && pwd)
R=${R:-"$D/modules/claude/continuous-work/retired-units.d/claude-work"}
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "retired-units.d file exists" "[ -f '$R' ]"
chk "file is the one line" \
  "[ \"\$(cat '$R')\" = 'claude-work clock 1728' ]"
chk "timers.tsv marks claude-work.timer retire" \
  "grep -q -P '^claude-work\.timer\tretire\t' '$D/wiki/inventory/timers.tsv'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
