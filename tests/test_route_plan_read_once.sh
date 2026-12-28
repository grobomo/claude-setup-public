#!/bin/bash
# Offline test for #3613 (part of #1728): one Router object reads
# card N once for plan_text and plan_hash; a failed read is not saved.
# shellcheck disable=SC2016,SC2034  # eval strings read by chk
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T/state; mkdir -p "$STATE_DIR"
cat >"$T/stub" <<'SH'
#!/bin/bash
echo "call $1" >>"$STUB_LOG"
if [ -f "$STUB_FAIL" ]; then rm -f "$STUB_FAIL"; exit 1; fi
printf 'Card #%s: t\n\n[body, by u]\nb\n\n' "$1"
printf '[comment by u]\nold\n\n[comment by u]\n'
printf '[L4] Plan: %s\n1. a\n2. b\n3. c\n' "$(cat "$STUB_PLAN")"
SH
chmod +x "$T/stub"
export ROUTE_CARDBODY_CMD=$T/stub STUB_LOG=$T/log
export STUB_FAIL=$T/fail STUB_PLAN=$T/plan
F=0
chk() { if eval "$2"; then echo "ok   $1"; else
  echo "FAIL $1"; F=1; fi; }
py() { python3 -I - "$S" <<PY
import importlib.machinery, sys
sys.dont_write_bytecode = True
m = importlib.machinery.SourceFileLoader(
    "rs", sys.argv[1]).load_module()
$1
PY
}
# Case 1: one object, plan_text twice, plan_hash once.
echo v1 >"$T/plan"; : >"$T/log"
OUT=$(py 'r = m.Router(True)
a = r.plan_text(1728); b = r.plan_text(1728)
h = r.plan_hash(1728)
print(a == b and "Plan: v1" in a and "3. c" in a)
print(h and h not in ("none",))')
chk "C1 same Plan each time" '[ "$(sed -n 1p <<<"$OUT")" = True ]'
chk "C1 hash present" '[ "$(sed -n 2p <<<"$OUT")" = True ]'
chk "C1 stub ran once" '[ "$(wc -l <"$T/log")" = 1 ]'
# Case 2: first read fails -> None, next call reads again.
: >"$T/log"; : >"$T/fail"
OUT=$(py 'r = m.Router(True)
print(r.plan_hash(1728)); print(r.plan_hash(1728) not in (None, "none"))')
chk "C2 failed read gives None" '[ "$(sed -n 1p <<<"$OUT")" = None ]'
chk "C2 next call reads again" '[ "$(sed -n 2p <<<"$OUT")" = True ]'
chk "C2 stub ran twice" '[ "$(wc -l <"$T/log")" = 2 ]'
# Case 3: two objects, Plan changes between them.
: >"$T/log"; echo v1 >"$T/plan"
OUT=$(py 'import os
r1 = m.Router(True); a = r1.plan_text(1728)
open(os.environ["STUB_PLAN"], "w").write("v2\n")
r2 = m.Router(True); b = r2.plan_text(1728)
print("Plan: v1" in a, "Plan: v2" in b)')
chk "C3 second object sees new Plan" '[ "$OUT" = "True True" ]'
chk "C3 stub ran once per object" '[ "$(wc -l <"$T/log")" = 2 ]'
exit $F
