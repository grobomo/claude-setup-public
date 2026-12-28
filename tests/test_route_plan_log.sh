#!/bin/bash
# Offline test for #3674 (part of #1728): plan_text/plan_hash and
# planner_draft read a P0 card's newest Plan from its plan-log issue first.
# shellcheck disable=SC2016,SC2034  # eval strings read by chk
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
R=${R:-"$D/tools/route-start"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T/state; mkdir -p "$STATE_DIR"
cat >"$T/stub" <<'SH'
#!/bin/bash
if [ "$1" = 30 ]; then
  [ -f "$STUB_FAIL30" ] && exit 1
  printf 'Card #30: log\n\n[comment by u]\n[L4 planner] Plan: LOGPLAN\n'
else
  printf 'Card #%s: t\n\n[comment by u]\n[L4 planner] Plan: CARDPLAN\n' "$1"
fi
SH
chmod +x "$T/stub"
export ROUTE_CARDBODY_CMD=$T/stub STUB_FAIL30=$T/fail30
F=0
chk() { if eval "$2"; then echo "ok   $1"; else
  echo "FAIL $1"; F=1; fi; }
py() { python3 -I - "$S" "$R" <<PY
import importlib.machinery, sys
sys.dont_write_bytecode = True
m = importlib.machinery.SourceFileLoader("rs", sys.argv[1]).load_module()
st = importlib.machinery.SourceFileLoader("st", sys.argv[2]).load_module()
$1
PY
}
CASE='r = m.Router(True)
print("LOGPLAN" in r.plan_text(20))
h = r.plan_hash(20)
m2 = m.Router(True); m2.plan_log_issue = lambda n: None
print(h != m2.plan_hash(20))'
# C1: map present -> issue 30 Plan
echo '{"20": 30}' >"$STATE_DIR/plan-log.json"
OUT=$(py "$CASE")
chk "C1 plan_text gives issue 30 Plan" '[ "$(sed -n 1p <<<"$OUT")" = True ]'
chk "C1 plan_hash is of issue 30 Plan" '[ "$(sed -n 2p <<<"$OUT")" = True ]'
DR='o = "u"
P = lambda b, t, a="u": {"body": b, "createdAt": t, "author": {"login": a}}
log = [P("[L4 planner] Plan: LOGPLAN", "2026-01-02")]
old = [P("[L4 planner] Plan: CARDPLAN", "2026-01-01")]
mgr = [P("[claude] Plan: M", "2026-01-03")]
print(st.planner_draft(old, o, log))
print(st.planner_draft(old + mgr, o, log))
print(st.planner_draft(old, o))'
OUT=$(py "$DR")
chk "C1 planner_draft gives issue 30 Plan" '[ "$(sed -n 1p <<<"$OUT")" = "Plan: LOGPLAN" ]'
chk "C2 newer manager Plan: no draft" '[ "$(sed -n 2p <<<"$OUT")" = None ]'
chk "C3 no log: card as before" '[ "$(sed -n 3p <<<"$OUT")" = "Plan: CARDPLAN" ]'
# C3 no plan-log.json
rm "$STATE_DIR/plan-log.json"
OUT=$(py 'r = m.Router(True); print(r.plan_text(20).strip()); print(st.plan_log_comments(20))')
chk "C3 plan_text reads card" 'grep -q CARDPLAN <<<"$OUT"'
chk "C3 no log comments" '[ "$(sed -n 2p <<<"$OUT")" = "[]" ]'
# C4 read of issue 30 fails
echo '{"20": 30}' >"$STATE_DIR/plan-log.json"; : >"$T/fail30"
OUT=$(py 'r = m.Router(True); print(r.plan_text(20).strip())')
chk "C4 failed log read: card 20" 'grep -q CARDPLAN <<<"$OUT"'
exit $F
