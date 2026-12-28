#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# #3673: a worker PR red on CI is sent back once per head.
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
  "statusCheckRollup": json.loads(sys.argv[4])}],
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
F='[{"name":"tests","status":"COMPLETED","conclusion":"FAILURE","startedAt":"2026-01-01T00:00:00Z"},{"name":"lint","status":"COMPLETED","conclusion":"FAILURE","startedAt":"2026-01-01T00:00:00Z"},{"name":"ok","status":"COMPLETED","conclusion":"SUCCESS","startedAt":"2026-01-01T00:00:00Z"}]'
P='[{"name":"tests","status":"IN_PROGRESS","conclusion":""}]'
cat >"$T/bin/secretary" <<S
#!/bin/sh
echo "\$*" >>$T/say.log
S
chmod +x "$T/bin/secretary"
export SECRETARY=$T/bin/secretary
says() { grep -c "^say " "$T/say.log" 2>/dev/null || true; }
printf '#!/bin/sh\necho "not merged: CI is red"\nexit 1\n' >"$T/bin/merge"
mklist body "$F"; : >"$T/say.log"; pass1
t "red: one comment" '[ "$(says)" = 1 ]'
t "red: names each failed check" 'grep -q "tests, lint\|lint, tests" "$T/say.log" && ! grep -q "ok," "$T/say.log"'
t "red: marker is the last line" 'tail -1 "$T/say.log" | grep -q "^<!-- manager: changes -->"'
: >"$T/say.log"; SWEEP_NOW=10001 pass1
t "same head: no second comment" '[ "$(says)" = 0 ]'
mklist body "$P"; : >"$T/say.log"; pass1
t "pending: no send-back" '[ "$(says)" = 0 ]'
cat >"$T/bin/merge" <<G
#!/bin/sh
echo "not merged: protected path .github/x"
exit 1
G
H=8$(printf '%039d' 0); mklist body "$F"; : >"$T/say.log"; pass1
t "protected: old comment" 'grep -q "not merged at commit" "$T/say.log" && ! grep -q "manager: changes" "$T/say.log"'
echo "pass $pass fail $fail"
[ "$fail" = 0 ]
