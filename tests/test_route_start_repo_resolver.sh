#!/usr/bin/env bash
# Tests (#1690, B9b): route-start and route-merge-green-prs take the
# card repo from tools/board_repo.py, not a bare REPO.
# Usage: bash tests/test_route_start_repo_resolver.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
printf 'REPO=own/work\nPUBLIC_REPO=own/pub\n' > "$T/board.env"
# fake gh: logs every call; issue 5 is in both repos, 7 only in the
# manager repo, 9 only in the worker repo.
cat > "$T/gh" <<'EOS'
#!/bin/sh
echo "$*" >> "$FAKE_LOG"
case "$*" in
  *repos/own/work/issues/5*|*repos/own/mgr/issues/5*) exit 0 ;;
  *repos/own/mgr/issues/7*|*repos/own/work/issues/9*) exit 0 ;;
  *"issue view"*) echo '{"title":"t","body":"b","labels":[],"comments":[]}'; exit 0 ;;
  *) exit 1 ;;
esac
EOS
chmod +x "$T/gh"
export BOARD_CONFIG=$T/board.env GH=$T/gh FAKE_LOG=$T/log
unset REPO MANAGER_REPO
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
py() { python3 -I - "$@" <<'EOP'
import sys, importlib.machinery, importlib.util
root = sys.argv[1]; sys.path.insert(0, root + "/tools")
l = importlib.machinery.SourceFileLoader("rs", root + "/tools/route-start")
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("rs", l))
l.exec_module(m)
try:
    print(m.card_repo(sys.argv[2]))
    if len(sys.argv) > 3:
        m.hint_only(sys.argv[2])
except SystemExit as e:
    print("EXIT", e.code)
EOP
}
: > "$T/log"
out=$(py "$ROOT" 5 2>&1)
check "1 no manager repo: worker repo, no gh probe" '[ "$out" = own/work ] && [ ! -s "$T/log" ]'
export MANAGER_REPO=own/mgr
out=$(py "$ROOT" 7 2>&1)
check "2 manager-only card: manager repo" '[ "$out" = own/mgr ]'
out=$(py "$ROOT" 9 2>&1)
check "3 worker-only card: worker repo" '[ "$out" = own/work ]'
out=$(py "$ROOT" 5 2>&1)
check "4 number in both repos: refused" '[[ "$out" == *"in both repos"* ]]'
: > "$T/log"
out=$(py "$ROOT" 7 read 2>&1)
check "5 issue view reads the resolved repo" 'grep -q "issue view 7 -R own/mgr" "$T/log"'
# merge side: manager step card goes to the manager repo
out=$(python3 -I -c "
import sys; sys.path.insert(0,'$ROOT/tools'); import board_repo as b
print(b.manager_repo(), b.board_repo())")
check "6 resolver gives mgr and work" '[ "$out" = "own/mgr own/work" ]'
out=$(grep -n 'config("REPO")\|board_conf("REPO")' "$ROOT/tools/route-start" "$ROOT/tools/route-merge-green-prs")
check "7 no bare REPO card lookups" '[ -z "$out" ]'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
