#!/bin/bash
# Offline test of known_lines() in check-office.py (#4573): an alert
# item lists matching RCA pages, open cards and a delegate draft;
# no match gives no Known lines. S=path overrides the script.
D=$(cd "$(dirname "$0")/../../../.." && pwd)
S=${S:-"$D/modules/claude/office-watchdog/check-office.py"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/state"; : >"$T/state/claude-work.log"
printf '[{"number":4401,"title":"retired keys again","body":""},{"number":9,"title":"x","body":"y"}]' >"$T/cards.json"
export STATE_DIR=$T/state KNOWN_CARDS_CMD="cat $T/cards.json"
kl() { python3 -I - "$S" "$1" "$2" <<'P'
import importlib.util as u, sys
sp = u.spec_from_file_location("co", sys.argv[1]); m = u.module_from_spec(sp); sp.loader.exec_module(m)
print(m.known_lines(sys.argv[2], sys.argv[3]))
P
}
F=0
chk() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; echo "$OUT"; F=1; fi; }
OUT=$(kl "worker:flow RETIRED-KEY" "flow RETIRED-KEY: 2 delegate keys retired")
chk "RCA page listed" 'grep -q "^Known RCA: wiki/rca/0069-retired" <<<"$OUT"'
chk "open card listed, other not" 'grep -q "^Known card: #4401" <<<"$OUT" && ! grep -q "#9$" <<<"$OUT"'
chk "delegate draft with evidence" 'grep -q "^Ready: tools/delegate .ALARM: .*--evidence $T/state/claude-work.log" <<<"$OUT"'
OUT=$(kl "worker:w1 ZZZZ" "w1 QQQQ-ZZZZ: nothing matches")
chk "no match: no Known lines" '[ -z "$OUT" ]'
# call sites: escalate() (item) and urgent_tier() put Known lines last
cs() { WATCHDOG_ESCALATE=1 python3 -I - "$S" "$1" <<'P'
import importlib.util as u, sys
sp = u.spec_from_file_location("co", sys.argv[1]); m = u.module_from_spec(sp); sp.loader.exec_module(m)
got = []
m.send = lambda a: (got.append(a) or (0, ""))
k, pr = "worker:flow RETIRED-KEY", "flow RETIRED-KEY: 2 delegate keys retired"
if sys.argv[2] == "item":
    m.action = lambda *a: "item"
    m.escalate(1000, {k: pr}, {k: {"n": 1}}, {})
else:
    m.urgent_tier(1000, True, {k: pr}, {k: {"n": 999}}, {}, "2026-01-01")
for a in got:
    print(a[3])
P
}
for W in item urgent; do
  OUT=$(cs "$W")
  chk "$W text ends with Known lines" 'tail -n 3 <<<"$OUT" | grep -q "^Ready: tools/delegate" && grep -q "^Known RCA: " <<<"$OUT"'
done
exit $F
