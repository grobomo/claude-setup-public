#!/usr/bin/env bash
# Tests #2909 (card #2902): old tools/board tests never write a master log
# outside the temp dir the runner gives them.
#  G1 the runner env sets MASTER_LOG_DIR inside the suite's temp HOME.
#  G2..: run old board tests with MASTER_LOG_DIR = a guard dir and a TRAP
#     HOME/XDG_STATE_HOME; the trap must stay empty (a test that unsets or
#     redirects the log, or reaches the default path, fails here).
#  G9 the check itself: a fake test that writes to the trap fails it.
# (Only master* files count: other state files are not this check.)
# Usage: bash tests/test_board_tests_isolate_master_log.sh
# shellcheck disable=SC2034  # vars are read inside eval
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }

# G1: the shared guard in the runner
got=$(env -u MASTER_LOG_DIR python3 -I - "$ROOT" <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("rlt", sys.argv[1] + "/tools/run-local-tests")
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("rlt", l)); l.exec_module(m)
print(m.suite_env("/h", "/t").get("MASTER_LOG_DIR", ""))
PY
)
check "G1 runner sets MASTER_LOG_DIR under the temp HOME" '[ "$got" = /h/master-log ]'

# run TEST: guard dir + trap dirs; prints files left in the trap
trapped() {
  local t=$1 g=$T/g.$$.$RANDOM tr=$T/trap.$$.$RANDOM
  mkdir -p "$g" "$tr"
  ( cd "$ROOT" && env -u BOARD_ORIGIN HOME="$tr" XDG_STATE_HOME="$tr/state" \
      MASTER_LOG_DIR="$g" TMPDIR="$T" timeout 300 bash "$t" >/dev/null 2>&1 )
  find "$tr" -type f -name "master*" 2>/dev/null
}
n=2
for t in tests/test_board_add_race.sh tests/test_board.sh; do
  [ -f "$ROOT/$t" ] || continue
  left=$(trapped "$t")
  check "G$n $t writes no file outside the guard dir" '[ -z "$left" ]'
  n=$((n+1))
done

# G9: a test that writes a master-log line to the default path is caught
cat > "$T/bad.sh" <<'B'
#!/usr/bin/env bash
mkdir -p "$XDG_STATE_HOME/claude-setup/master-log"; : > "$XDG_STATE_HOME/claude-setup/master-log/master.jsonl"
B
left=$(trapped "$T/bad.sh")
check "G9 the trap catches a test writing the default log" '[ -n "$left" ]'

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
