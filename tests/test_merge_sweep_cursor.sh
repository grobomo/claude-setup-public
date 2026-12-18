#!/bin/bash
# shellcheck disable=SC2016  # checks are eval strings
# Tests for the merge sweep's order (#1430): OK-file PRs first,
# rotating cursor, clean stop on budget. 30 fake draft PRs (a draft
# is logged and skipped, no gh calls), fake gh lists them.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/rv" "$T/st"
python3 - "$T/list.json" <<'PY'
import json, sys
h = "%040d"
prs = [{"number": n, "headRefName": f"claude2/{n}-x",
        "headRefOid": h % n, "isDraft": True} for n in range(1, 31)]
json.dump(prs, open(sys.argv[1], "w"))
PY
cat >"$T/bin/gh" <<G
#!/bin/sh
case "\$1 \$2" in "pr list") cat "$T/list.json" ;; *) echo '[]' ;; esac
G
printf '#!/bin/sh\necho "[]"\n' >"$T/bin/board"
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH GH=$T/bin/gh BOARD=$T/bin/board
export PR_REPO=o/p REVIEW_DIR=$T/rv STATE_DIR=$T/st XDG_STATE_HOME=$T/x
export SECRETARY=/bin/true
SW=$D/tools/route-merge-green-prs
run() { "$SW" >"$T/out$1" 2>&1; echo $? >"$T/rc$1"; }
seen() { grep -o 'PR [0-9]*' "$T/out$1" | grep -v cursor | awk '{print $2}'; }
export SWEEP_MAX_PRS=10
run 1; run 2; run 3
t "run 1 handles 1..10" '[ "$(seen 1 | head -1)" = 1 ] && [ "$(seen 1 | sed -n 10p)" = 10 ]'
t "run 2 starts after cursor 10" '[ "$(seen 2 | head -1)" = 11 ]'
t "every PR handled within 3 runs" '[ "$(cat "$T"/out[123] | grep -o "PR [0-9]* (" | sort -u | wc -l)" = 30 ]'
t "budget hit: exit 0" '[ "$(cat "$T/rc1")" = 0 ]'
t "budget hit: log line" 'grep -q "sweep: reached 10 of 30 PRs, cursor PR 10" "$T/out1"'
t "cursor saved" '[ "$(python3 -I -c "import json,sys;print(json.load(open(sys.argv[1]))[\"cursor\"])" "$T/st/merge-sweep.json")" = 30 ]'
run 4
t "cursor wraps to the start" '[ "$(seen 4 | head -1)" = 1 ]'
# a PR with an OK file on its head, last in the list, cursor at 10
printf 'ok\n' >"$T/rv/pr-30-$(printf '%040d' 30 | cut -c1-12).ok"
run 5
t "OK-file PR 30 handled first in the run" '[ "$(seen 5 | head -1)" = 30 ] && [ "$(seen 5 | sed -n 2p)" = 11 ]'
t "OK-file PR does not move the cursor" 'grep -q "cursor PR 19" "$T/out5"'
SWEEP_MAX_PRS=0 SWEEP_BUDGET=0 run 6
t "time budget: stops, exit 0" '[ "$(cat "$T/rc6")" = 0 ] && grep -q "reached 0 of 30" "$T/out6"'
SWEEP_MAX_PRS=0 run 7
t "no budget hit: no reached line" '! grep -q "sweep: reached" "$T/out7"'
# a call that hangs on PR 15 (non-draft): the outer timeout kills
# the run; the next run must start after the last finished PR (14)
python3 - "$T/list.json" <<'PY'
import json, sys
prs = json.load(open(sys.argv[1]))
prs[14]["isDraft"] = False
json.dump(prs, open(sys.argv[1], "w"))
PY
# route-prs is the first outside call a non-draft PR makes
printf '#!/bin/sh\nsleep 60\n' >"$T/bin/route-hang"
chmod +x "$T/bin/route-hang"
cur() { python3 -I -c "import json,sys;print(json.load(open(sys.argv[1]))[\"cursor\"])" "$T/st/merge-sweep.json"; }
python3 -I -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d["cursor"]=10;json.dump(d,open(p,"w"))' "$T/st/merge-sweep.json"
SWEEP_MAX_PRS=0 ROUTE_PRS_CMD=$T/bin/route-hang timeout 5 "$SW" >"$T/out8" 2>&1
t "hang on PR 15: cursor 14 saved before the kill" '[ "$(cur)" = 14 ]'
SWEEP_MAX_PRS=2 run 9  # PR 30 (OK file) first
t "next run starts at PR 15, not 11" '[ "$(seen 9 | sed -n 2p)" = 15 ]'
echo "pass $pass fail $fail"
[ "$fail" = 0 ]
