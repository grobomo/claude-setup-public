#!/bin/bash
# #3008: a clean repo-fingerprints run stores one check.done line through the
# real tools/master-log (level 0 lines are dropped before the rule is read).
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
cat >"$T/run.py" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("cf", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
lst = lambda owner: ["a"]
refs = lambda owner, n: {"refs/heads/main": "abc"}
base = sys.argv[2]
sys.exit(m.main(["own", base, "--init"], lst, refs) or m.main(["own", base], lst, refs))
PY
export MASTER_LOG_DIR="$T/log"; mkdir -p "$MASTER_LOG_DIR"
unset MASTER_LOG_CMD MASTER_LOG_OFF
chk "clean run exits 0" "python3 -I '$T/run.py' '$D/modules/monitoring/repo-fingerprints/check-repo-fingerprints.py' '$T/base'"
chk "one check.done line stored" \
  "[ \$(cat '$MASTER_LOG_DIR'/master.jsonl 2>/dev/null | grep -c '\"kind\": *\"check.done\"') = 1 ]"
chk "stored at level 1" "grep -q '\"level\": *1' '$MASTER_LOG_DIR/master.jsonl'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
