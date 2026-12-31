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
exit $F
