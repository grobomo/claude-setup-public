#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC1091  # eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4334: split 1 filed an "(assign-of-1199)" card (labels assign-of-1199
# and worker-ok, never p0-of-9); split 2 with the same draft must list it
# as in progress. A twin-only "found nothing again" end keeps its reasons
# in claude-work.log. RS= / S= override the scripts (run-mutation).
# shellcheck disable=SC2016  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
RS=${RS:-"$D/tools/route-start"}
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else
  echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/state"
export STATE_DIR=$T/state ROUTE_OWNER=owner
OUT=$(python3 -I - "$RS" <<'PY' 2>&1
import importlib.machinery as m, importlib.util as u, json, sys
l = m.SourceFileLoader("rs", sys.argv[1])
rs = u.module_from_spec(u.spec_from_loader("rs", l)); l.exec_module(rs)
plan = "[L4 planner] Plan:\n1. Fix x (assign-of-1199) (dl-a)"
def gh(*a):
    if a[:2] == ("issue", "view"):
        return json.dumps({"state": "OPEN", "title": "t", "body": "b",
                           "comments": [{"author": {"login": "owner"}, "body": plan}]})
    if a[:2] == ("issue", "list"):
        lab = a[a.index("--label") + 1]
        return json.dumps([{"number": 4253, "title": "Fix x (assign-of-1199)"}]
                          if lab == "assign-of-1199" else [])
    return "[]"
rs.gh, rs.card_repo, rs.config = gh, lambda n: "o/r", lambda k: "o/p"
rs.board_status = lambda: {"4253": "Queued"}
rs.plan_log_comments = lambda n: []
rs.pr_files = lambda *a: []
print(rs.split_prompt("claude4", 9, 3))
PY
)
chk "A1 split 2 lists the assign-of card in progress" \
  '[[ $OUT == *"- #4253 [Queued] Fix x"* ]]'
chk "A2 no (none) under In progress" \
  '! sed -n "/^In progress/,/^Done/p" <<<"$OUT" | grep -q "^(none)"'
OUT=$(python3 -I - "$S" <<'PY' 2>&1
import importlib.machinery as m, importlib.util as u, sys, types
l = m.SourceFileLoader("rc", sys.argv[1])
rc = u.module_from_spec(u.spec_from_loader("rc", l)); l.exec_module(rc)
class C:
    def execute(self, *a):
        return types.SimpleNamespace(fetchone=lambda: ("h1",))
mem = {"item": "h1"}
r = types.SimpleNamespace(dry=False, c=C(), plan_hash=lambda n: "h1",
                          split_mem=lambda n, v=None: mem,
                          split_sig=lambda n, c: [],
                          split_empty=lambda *a: 1 / 0)
rc.Router.split_nothing(r, 9, "claude4", [], refused=[("Fix x", "4253")],
                        asked=1, overlaps=[("Fix y", "77")])
PY
)
LOG=$(cat "$T/state/claude-work.log" 2>/dev/null)
chk "B1 says found nothing again" '[[ $OUT == *"found nothing again"* ]]'
chk "B2 twin reason kept in log" '[[ $LOG == *"Fix x refused as twin of #4253"* ]]'
chk "B3 overlap reason kept in log" '[[ $LOG == *"Fix y skipped, overlaps open PR 77"* ]]'
echo "passed $P failed $F"
[ "$F" = 0 ]
