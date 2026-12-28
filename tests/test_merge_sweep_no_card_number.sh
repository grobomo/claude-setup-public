#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# #3707: the gates refuse a PR with no card number in its title: one
# secretary item per head tells the manager to add "(part of #CARD)".
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/rv" "$T/st"
HA=a$(printf '%039d' 0)
HB=b$(printf '%039d' 0)
mklist() { python3 - "$T/list.json" "$1" "$2" <<'PY'
import json, sys
json.dump([{"number": 7, "headRefName": "claude2/7-x", "headRefOid": sys.argv[2],
  "title": sys.argv[3], "isDraft": False, "mergeStateStatus": "CLEAN",
  "mergeable": "MERGEABLE", "body": "b",
  "statusCheckRollup": [{"status": "COMPLETED", "conclusion": "SUCCESS"}]}],
  open(sys.argv[1], "w"))
PY
}
cat >"$T/bin/gh" <<G
#!/bin/sh
case "\$1 \$2" in "pr list") cat "$T/list.json" ;; "api --method") echo 0 ;; *) echo '[]' ;; esac
G
printf '#!/bin/sh\necho "[]"\n' >"$T/bin/route"
printf '#!/bin/sh\necho "[]"\n' >"$T/bin/board"
cat >"$T/bin/merge" <<G
#!/bin/sh
echo run >>$T/merge.log
case "\$(cat $T/title)" in
  *"(part of #"*) echo "not merged: needs-main-review"; exit 1 ;;
esac
echo "not merged: no card number in the PR title; cannot check blocked"
exit 1
G
cat >"$T/bin/sec" <<G
#!/bin/sh
[ "\$1 \$2" = "add-local alert" ] && printf '%s | %s\n' "\$3" "\$4" >>$T/items.log
exit 0
G
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH GH=$T/bin/gh BOARD=$T/bin/board
export ROUTE_PRS_CMD=$T/bin/route SELF_MERGE_CMD=$T/bin/merge SECRETARY=$T/bin/sec
export PR_REPO=o/p REVIEW_DIR=$T/rv STATE_DIR=$T/st XDG_STATE_HOME=$T/x
export SWEEP_NOW=10000 SWEEP_NO_RECHECK_S=0
SW=$D/tools/route-merge-green-prs
sweep() { out=$("$SW" 2>&1); }
items() { grep -c "no card number" "$T/items.log" 2>/dev/null || true; }
echo "Fix the sweep" >"$T/title"; mklist "$HA" "Fix the sweep"; : >"$T/items.log"
sweep
t "not merged" '! grep -q "all gates passed, merged" <<<"$out"'
t "one item" '[ "$(items)" = 1 ]'
t "item names PR 7" 'grep -q "^PR 7: no card number | PR 7 " "$T/items.log"'
t "item says how to fix" 'grep -q "Add .(part of #CARD). to the title" "$T/items.log"'
sweep
t "same head: no new item" '[ "$(items)" = 1 ]'
t "same head: gates did run again" '[ "$(grep -c run "$T/merge.log")" = 2 ]'
mklist "$HB" "Fix the sweep"; sweep
t "new head: one more item" '[ "$(items)" = 2 ]'
echo "x (part of #12)" >"$T/title"; mklist "$HB" "x (part of #12)"; : >"$T/items.log"
rm -f "$T/st/"*; sweep
t "titled part of: no such item" '[ "$(items)" = 0 ]'
echo "pass $pass fail $fail"
[ "$fail" = 0 ]
