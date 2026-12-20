#!/bin/bash
# Tests (#1696, B9b): secretary say and route-act take the card repo
# from board_repo; a bare #N in both repos is refused, a full ref works.
# shellcheck disable=SC2034  # vars read in eval'd checks
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
printf 'REPO=o/work\nMANAGER_REPO=o/mgr\n' > "$T/board.env"
# fake gh: issue 7 in both repos, 8 only in o/mgr; logs every call
cat > "$T/gh" <<'G'
#!/bin/bash
echo "$*" >> "$GHLOG"
case "$*" in
  *"repos/o/work/issues/7"*|*"repos/o/mgr/issues/7"*|*"repos/o/mgr/issues/8"*) echo 7; exit 0 ;;
  "issue edit"*|"label create"*) exit 0 ;;
  "issue view 7 --repo"*|"issue view 8 --repo o/mgr"*) exit 0 ;;
  "api repos/o/work "*) echo o/work; exit 0 ;;
  "api repos/o/mgr "*) echo o/mgr; exit 0 ;;
esac
exit 1
G
chmod +x "$T/gh"
export GH=$T/gh GHLOG=$T/log BOARD_CONFIG=$T/board.env SECRETARY_DB=$T/s.db BOARD_CMD='' STATE_DIR=$T SECRETARY_REPOS=$T/r.conf
printf 'o/work -\n' > "$T/r.conf"; : > "$GHLOG"
out=$("$ROOT/tools/secretary" say --no-ask '#7' 'hi' 2>&1); rc=$?
check "1 bare #7 in both repos is refused" '[ $rc -eq 2 ] && [[ "$out" == *"in both"* ]]'
out=$("$ROOT/tools/secretary" say --no-ask 'o/mgr#7' 'hi' 2>&1); rc=$?
check "2 full ref works" '[ $rc -eq 0 ]'
out=$("$ROOT/tools/secretary" say --no-ask '#8' 'hi' 2>&1); rc=$?
check "3 bare #8 (only manager repo) is accepted" '[ $rc -eq 0 ]'
out=$("$ROOT/tools/route-act" unlabel 7 2>&1); rc=$?
check "4 route-act refuses bare 7 in both" '[ $rc -eq 2 ] && [[ "$out" == *"both"* ]]'
: > "$GHLOG"
out=$("$ROOT/tools/route-act" unlabel 8 2>&1); rc=$?
check "5 route-act uses the repo that has 8" '[ $rc -eq 0 ] && grep -q "issue edit 8 -R o/mgr" "$GHLOG"'
printf 'REPO=o/work\n' > "$T/board.env"; : > "$GHLOG"
out=$("$ROOT/tools/route-act" relabel 7 2>&1); rc=$?
check "6 no split: worker repo, no lookup" '[ $rc -eq 0 ] && grep -q "issue edit 7 -R o/work" "$GHLOG"'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
