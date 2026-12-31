#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4498 (decision 0319): the P0 log callers (answer-flag, route-act relabel
# and adopt, board block), the guard (router and workers never log), the
# daily check (--check, rule p0-log), the router never counting #4455 as
# untriaged, and the comms app P0 log link.
R="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T/s; mkdir -p "$STATE_DIR"
export CLAUDE_AGENT=manager
rows=$STATE_DIR/p0-actions.tsv
f() { echo "FAIL $1"; exit 1; }
n() { [ -f "$rows" ] && wc -l < "$rows" || echo 0; }
# stubs
printf '#!/bin/bash\nexit 0\n' > "$T/ok"; chmod +x "$T/ok"
printf '#!/bin/bash\nexit 0\n' > "$T/hook"; chmod +x "$T/hook"
printf '#!/bin/bash\necho own/board\nexit 0\n' > "$T/gh"; chmod +x "$T/gh"
echo "REPO=own/board" > "$T/board.env"
echo '{"card": 5, "kind": "flag", "text": "x"}' > "$T/flags"
export REPO=own/board SECRETARY=$T/ok ROUTE_ACT_CMD=$T/ok ROUTE_FLAGS=$T/flags CLAIM_GATE_HOOK=$T/hook
# 1 answer-flag logs one row naming the card
"$R/tools/answer-flag" 5 "go on" >/dev/null 2>&1
[ "$(n)" = 1 ] && grep -q '#5$' "$rows" || f "answer-flag not logged"
# 2 route-act relabel and adopt log (gh stubbed)
export GH=$T/gh BOARD_CONFIG=$T/board.env BOARD=$T/ok SECRETARY=$T/ok
"$R/tools/route-act" relabel 7 >/dev/null 2>&1
grep -q 'route-act relabel' "$rows" || f "relabel not logged"
"$R/tools/route-act" adopt 8 3 >/dev/null 2>&1
grep -q 'route-act adopt into #3' "$rows" || f "adopt not logged"
# 2b a failed gh edit leaves no row and keeps its exit status
printf '#!/bin/bash\n[ "$2" = edit ] && exit 1\necho own/board\n' > "$T/gh-bad"; chmod +x "$T/gh-bad"
b=$(n)
GH=$T/gh-bad "$R/tools/route-act" relabel 9 >/dev/null 2>&1 && f "relabel hid a failed edit"
GH=$T/gh-bad "$R/tools/route-act" adopt 9 3 >/dev/null 2>&1 && f "adopt hid a failed edit"
[ "$(n)" = "$b" ] || f "failed edit still logged"
# 3 guard: router flag and worker names never log
b=$(n)
P0_LOG_OFF=1 "$R/tools/log-p0-action" a b c d; [ "$(n)" = "$b" ] || f "router logged"
CLAUDE_AGENT=claude3 "$R/tools/log-p0-action" a b c d; [ "$(n)" = "$b" ] || f "worker logged"
# 4 --check: no P0 -> nothing; P0 and no row -> one rule; P0 and fresh row -> nothing
rm -f "$rows" "$STATE_DIR/manager-rules.log"
"$R/tools/log-p0-action" --check; [ ! -s "$STATE_DIR/manager-rules.log" ] || f "rule without P0"
echo '{"card": 1728, "when": 1}' > "$STATE_DIR/P0"
"$R/tools/log-p0-action" --check
grep -q '"rule": "rule:p0-log"' "$STATE_DIR/manager-rules.log" || f "missing row not flagged"
rm -f "$STATE_DIR/manager-rules.log"
"$R/tools/log-p0-action" s d w "#1"
"$R/tools/log-p0-action" --check; [ ! -s "$STATE_DIR/manager-rules.log" ] || f "fresh row flagged"
printf '2020-01-01 00:00 UTC\ts\td\tw\t#1\n' > "$rows"
"$R/tools/log-p0-action" --check
grep -q 'rule:p0-log' "$STATE_DIR/manager-rules.log" || f "old row not flagged"
# 5 router: #4455 (manager label) is not untriaged, other held P0 cards are
mkdir -p "$T/rs"
python3 -I - "$R" "$T/rs" <<'PY' || f "router untriaged"
import importlib.machinery as m, importlib.util as u, os, sys
os.environ["STATE_DIR"] = sys.argv[2]
os.environ["UNTRIAGED_MIN"] = "0"
ld = m.SourceFileLoader("rc", sys.argv[1] + "/tools/route-cards-to-workers")
mod = u.module_from_spec(u.spec_from_loader(ld.name, ld)); ld.exec_module(mod)
def c(n): return {"number": n, "status": "Queued", "state": "OPEN", "prio": 1, "labels": ["manager"]}
out = mod.untriaged([c(4455), c(9)], 1000, True)
assert [x["card"] for x in out] == [9], out
assert not mod.for_workers(c(4455))  # never started
PY
# 6 comms app: p0_view() really carries the log card number (file set, and
# unreadable file -> 0); the bar has the link
echo "4498 " > "$T/logcard"
echo '{"card": 1728, "when": 1}' > "$STATE_DIR/P0"
python3 -I - "$R" "$T/logcard" <<'PY' || f "p0_view log"
import importlib.util, os, sys
os.environ["P0_LOG_CARD_FILE"] = sys.argv[2]
sp = importlib.util.spec_from_file_location(
    "srv", sys.argv[1] + "/modules/comms-app/serve-comms-app.py")
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
d = m.p0_view()
assert d and d["card"] == 1728 and d["log"] == 4498, d
os.environ["P0_LOG_CARD_FILE"] = sys.argv[2] + ".missing"
assert m.p0_view()["log"] == 0
PY
grep -q 'id="p0log"\|lk.id="p0log"' "$R/modules/comms-app/serve-comms-app.py" || f "no P0 log link"
# 7 board block caller: log_p0_action() runs log-p0-action (one row naming
# the card); main() calls it right after b.block(). The gh-backed block()
# itself is not run here (needs gh).
rm -f "$rows"
python3 -I - "$R" <<'PY' || f "board log_p0_action"
import importlib.machinery as m, importlib.util as u, sys
ld = m.SourceFileLoader("bd", sys.argv[1] + "/tools/board")
mod = u.module_from_spec(u.spec_from_loader(ld.name, ld)); ld.exec_module(mod)
mod.log_p0_action("77", "board block", "waits on #3")
PY
grep -q 'board block.*#77$' "$rows" || f "board block not logged"
grep -A1 'b.block(a\[1\]' "$R/tools/board" | grep -q 'log_p0_action(a\[1\]' || f "main does not log block"
echo PASS
