#!/bin/bash
# #1114: run the router's REAL default planner command (no
# ROUTE_PLANNER_CMD stub) as a dry run, so a missing exec bit,
# a bad interpreter or a bad path fails CI.
set -u
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/plans" "$T/state"
CMD=$(python3 -I -c '
import importlib.machinery as m, sys
print(m.SourceFileLoader("r", sys.argv[1]).load_module().PLANNER_CMD)
' tools/route-cards-to-workers) || { echo "FAIL load"; exit 1; }
echo "cmd: $CMD"
read -r -a ARGV <<<"$CMD"
OUT=$(STATE_DIR="$T/state" PLANS_DIR="$T/plans" \
  PLANNER_BACKLOG="$T/backlog" ROUTE_BOARD_CMD=false \
  "${ARGV[@]}" 2>&1); RC=$?
if [ "$RC" = 0 ]; then
  echo "ok - default planner cmd runs (dry run)"
  echo "passed 1, failed 0"
else
  echo "FAIL - rc=$RC: $OUT"; echo "passed 0, failed 1"; exit 1
fi
