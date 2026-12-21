#!/usr/bin/env bash
# Tests (#1893, B9b): every card read and write in tools/route-start goes
# through the board_repo resolver: a manager card id reaches the manager
# repo, a worker card id the worker repo, never the bare REPO.
# Usage: bash tests/test_route_start_board_repo.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
RS=${ROUTE_START:-$ROOT/tools/route-start}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
printf 'REPO=own/work\nMANAGER_REPO=own/mgr\nPUBLIC_REPO=own/pub\n' > "$T/board.env"
# fake gh: card 7 only in the manager repo, card 9 only in the worker repo
cat > "$T/gh" <<'EOS'
#!/bin/sh
echo "$*" >> "$FAKE_LOG"
case "$*" in
  *repos/own/mgr/issues/7*|*repos/own/work/issues/9*) exit 0 ;;
  *"issue view"*) echo '{"title":"t","body":"b","labels":[],"comments":[],"state":"OPEN"}'; exit 0 ;;
  *"api repos/"*) exit 1 ;;
  *) exit 0 ;;
esac
EOS
chmod +x "$T/gh"
export BOARD_CONFIG=$T/board.env GH=$T/gh FAKE_LOG=$T/log
unset REPO MANAGER_REPO
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
py() { python3 -I - "$RS" "$ROOT" "$@" <<'EOP'
import sys, importlib.machinery, importlib.util
rs, root = sys.argv[1], sys.argv[2]; sys.path.insert(0, root + "/tools")
l = importlib.machinery.SourceFileLoader("rs", rs)
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("rs", l))
l.exec_module(m)
try:
    if sys.argv[3] == "repo":
        print(m.card_repo(sys.argv[4]))
    else:
        m.two_processes(sys.argv[4], ["a", "b"])
except SystemExit as e:
    print("EXIT", e.code)
EOP
}
out=$(py repo 7 2>&1)
check "1 manager card id -> manager repo" '[ "$out" = own/mgr ]'
out=$(py repo 9 2>&1)
check "2 worker card id -> worker repo" '[ "$out" = own/work ]'
: > "$T/log"
out=$(py write 7 2>&1)
check "3 write on manager card hits manager repo only" \
  'grep -q "issue edit 7 -R own/mgr" "$T/log" && grep -q "issue comment 7 -R own/mgr" "$T/log" && ! grep -q "issue .* -R own/work" "$T/log"'
: > "$T/log"
out=$(py write 9 2>&1)
check "4 write on worker card hits worker repo only" \
  'grep -q "issue edit 9 -R own/work" "$T/log" && ! grep -q "issue .* -R own/mgr" "$T/log"'
out=$(cd "$ROOT" && ROOT=$ROOT tools/check-card-repo-audit --list | grep -x tools/route-start)
check "5 audit no longer flags route-start" '[ -z "$out" ]'
out=$(grep -vE '^[[:space:]]*#' "$ROOT/tools/card-repo-audit.allowlist" | grep '^tools/route-start:')
check "6 allowlist has no route-start line" '[ -z "$out" ]'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
