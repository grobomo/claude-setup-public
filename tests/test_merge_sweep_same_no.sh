#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# #3605: a PR the gates refused is not checked again until its head,
# body, CI rollup, .ok or saved review file changes, or
# SWEEP_NO_RECHECK_S passes.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/rv" "$T/st"
H=7$(printf '%039d' 0)
mklist() { python3 - "$T/list.json" "$H" "$1" "$2" <<'PY'
import json, sys
json.dump([{"number": 5, "headRefName": "claude2/5-x", "headRefOid": sys.argv[2],
  "isDraft": False, "mergeStateStatus": "CLEAN", "mergeable": "MERGEABLE",
  "body": sys.argv[3],
  "statusCheckRollup": [{"status": "COMPLETED", "conclusion": sys.argv[4]}]}],
  open(sys.argv[1], "w"))
PY
}
cat >"$T/bin/gh" <<G
#!/bin/sh
echo "\$*" >>"$T/gh.log"
case "\$1 \$2" in "pr list") cat "$T/list.json" ;; "api --method") echo 0 ;; *) echo '[]' ;; esac
G
printf '#!/bin/sh\necho "$*" >>%s/route.log\necho "[]"\n' "$T" >"$T/bin/route"
cat >"$T/bin/merge" <<G
#!/bin/sh
echo run >>$T/merge.log
if [ -f $T/mergeok ]; then exit 0; fi
echo "not merged: needs-main-review"
exit 1
G
printf '#!/bin/sh\necho "[]"\n' >"$T/bin/board"
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH GH=$T/bin/gh BOARD=$T/bin/board
export ROUTE_PRS_CMD=$T/bin/route SELF_MERGE_CMD=$T/bin/merge SECRETARY=/bin/true
export PR_REPO=o/p REVIEW_DIR=$T/rv STATE_DIR=$T/st XDG_STATE_HOME=$T/x
export SWEEP_NOW=10000
SW=$D/tools/route-merge-green-prs
per_pr() { grep -cE "pr (view|diff|checks) 5|pulls/5|issues/5" "$T/gh.log" || true; }
runs() { grep -c run "$T/merge.log" 2>/dev/null || true; }
pass1() { : >"$T/gh.log"; : >"$T/route.log"; : >"$T/merge.log"; out=$("$SW" 2>&1); [ -n "${DBG:-}" ] && echo "$out" >&2; }
mklist body SUCCESS
pass1
t "first pass: gates run" '[ "$(runs)" = 1 ]'
pass1
t "same state: self-merge-pr not run" '[ "$(runs)" = 0 ]'
t "same state: route-prs not run" '[ ! -s "$T/route.log" ]'
t "same state: no gh call for the PR" '[ "$(per_pr)" = 0 ]'
t "same state: one skip line" '[ "$(grep -c "PR 5: unchanged since the last no at 7000000, skip" <<<"$out")" = 1 ]'
touch "$T/rv/pr-5-${H:0:12}.ok"; pass1
t "new .ok: gates run again" '[ "$(runs)" = 1 ]'
pass1
t "after .ok: skipped again" '[ "$(runs)" = 0 ]'
touch "$T/rv/pr-5-${H:0:12}-abc.md"; pass1
t "new saved review: gates run again" '[ "$(runs)" = 1 ]'
mklist body2 SUCCESS; pass1
t "new body: gates run again" '[ "$(runs)" = 1 ]'
mklist body2 FAILURE; pass1
t "CI rollup change: gates run again" '[ "$(runs)" = 1 ]'
pass1
t "unchanged again: skipped" '[ "$(runs)" = 0 ]'
SWEEP_NOW=12000 pass1
t "older than SWEEP_NO_RECHECK_S: gates run again" '[ "$(runs)" = 1 ]'
touch "$T/mergeok"; SWEEP_NOW=14000 pass1
t "re-check merges" 'grep -q "PR 5 (#5, claude2): all gates passed, merged" <<<"$out"'
t "merge drops the skip mark" '! grep -q sameno "$T/st/merge-sweep.json"'
echo "pass $pass fail $fail"
[ "$fail" = 0 ]
