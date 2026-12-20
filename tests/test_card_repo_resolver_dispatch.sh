#!/bin/bash
# Tests (#1691, B9b of #1420): dispatch-queued-cards, unblock-cards and
# report-l1-dispatch take the card repo from tools/board_repo.py.
# One fixture without a split (MANAGER_REPO unset), one with.
# Usage: bash tests/test_card_repo_resolver_dispatch.sh
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0; out=
check() {
  if eval "$2"; then pass=$((pass+1)); echo "PASS  $1"
  else fail=$((fail+1)); echo "FAIL  $1"; echo "      out: $out"; fi
}
mkdir "$T/s"
# fake gh: logs its args; answers issue list / view / edit
cat > "$T/gh" <<EOS
#!/bin/sh
echo "\$*" >> "$T/gh.log"
case "\$*" in
  *"issue list"*"--label blocked"*) echo '[{"number":9,"comments":[{"body":"Blocked: waits on #3"}]}]' ;;
  *"issue list"*) echo '[]' ;;
  *"issue view"*) echo '{"state":"CLOSED"}' ;;
esac
EOS
printf '#!/bin/sh\necho "$*" >>"%s/say.log"\n' "$T" > "$T/secretary"
printf '#!/bin/sh\necho "[{\\"number\\":9,\\"state\\":\\"OPEN\\",\\"labels\\":[\\"blocked\\"]}]"\n' > "$T/cards"
chmod +x "$T/gh" "$T/secretary" "$T/cards"
echo '{}' > "$T/l1.empty"
printf '%s\n' '{"at":"2026-12-20 01:00:00","mode":"dispatch","issue":"o/w#4","labelled":false,"why":"label: boom"}' > "$T/l1.log"

run_all() {  # runs the three tools; logs in gh.log, say.log, $T/rep.out
  rm -f "$T/gh.log" "$T/say.log"
  export GH_BIN=$T/gh GH=$T/gh SECRETARY=$T/secretary CARDS_CMD=$T/cards
  export STATE_DIR=$T/st BOARD_CONFIG=$T/none PUBLIC_REPO=o/code
  export UNBLOCK_AFTER_CACHE=$T/after.json BOARD_BIN=true L1_DISPATCH=0
  python3 -I "$D/tools/dispatch-queued-cards" >"$T/disp.out" 2>&1; DRC=$?
  "$D/tools/unblock-cards" >"$T/unb.out" 2>&1; URC=$?
  L1_LOG=$T/l1.log python3 -I "$D/tools/report-l1-dispatch" --days 9999 >"$T/rep.out" 2>&1
}

# no split: worker repo only
unset MANAGER_REPO; export REPO=o/w
run_all
check "1 no split: dispatch lists the worker repo" 'grep -q "issue list -R o/w " "$T/gh.log" && [ $DRC = 0 ]'
check "2 no split: unblock edits the worker repo, says a full ref" 'grep -q "issue edit 9 -R o/w --remove-label blocked" "$T/gh.log" && grep -q "o/w#9" "$T/say.log"'
check "3 no split: report hint has no -R (unchanged)" 'grep -q "gh issue edit 4 --add-label worker-ok" "$T/rep.out"'

# split: cards stay read from the worker repo, never the manager repo
export REPO=o/w MANAGER_REPO=o/m
run_all
check "4 split: no gh call names the manager repo" '! grep -q "o/m" "$T/gh.log" && grep -q "issue list -R o/w " "$T/gh.log"'
check "5 split: unblock says o/w#9" 'grep -q "o/w#9" "$T/say.log" && ! grep -q "o/m" "$T/say.log"'
check "6 split: report hint names the worker repo" 'grep -q "gh issue edit 4 -R o/w --add-label worker-ok" "$T/rep.out"'

# the resolver validates: a malformed REPO is no repo, not a gh argument
unset MANAGER_REPO; export REPO=notarepo
run_all
check "7 bad REPO: dispatch exits 2, unblock refuses, no gh call" '[ $DRC = 2 ] && [ $URC = 2 ] && [ ! -e "$T/gh.log" ]'

# the resolver reads board.env (BOARD_CONFIG)
unset REPO; printf 'REPO=o/fromfile\n' > "$T/board.env"
run_all
export BOARD_CONFIG=$T/board.env
rm -f "$T/gh.log"; python3 -I "$D/tools/dispatch-queued-cards" >/dev/null 2>&1
check "8 REPO from board.env reaches dispatch" 'grep -q "issue list -R o/fromfile " "$T/gh.log"'

# the audit sees no hard-coded repo in the three tools
out=$(ROOT=$D "$D/tools/check-card-repo-audit" --list)
check "9 audit lists none of the three tools" '! grep -qE "dispatch-queued-cards|unblock-cards|report-l1-dispatch" <<<"$out"'
echo "$pass passed, $fail failed"; [ $fail = 0 ]
