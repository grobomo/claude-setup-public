#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# Offline tests for #3950: tools/migrate-assign-names moves the retired PIN
# state to ASSIGN and relabels open pin-of-N cards; the router, planner's
# helpers and the app read both until then. Fake gh, throwaway STATE_DIR.
D=$(cd "$(dirname "$0")/.." && pwd)
M=${M:-"$D/tools/migrate-assign-names"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/state/PIN" "$T/state/PIN-UNTIL" "$T/state/PIN-SAVED" "$T/state/ASSIGN"
echo 20 >"$T/state/PIN/claude2"; echo 99 >"$T/state/PIN/claude3"; echo 5 >"$T/state/PIN-UNTIL/claude2"
echo 77 >"$T/state/ASSIGN/claude3"; echo 4079 >"$T/state/PIN-SAVED/claude6"
cat >"$T/gh" <<'G'
#!/bin/bash
echo "$*" >>"$GHLOG"
if [ "$1 $2" = "issue list" ]; then printf '30 pin-of-20\n31 pin-of-20\n'; fi
G
chmod +x "$T/gh"
# #4277: a recording fake, never the real gh label create
printf '#!/bin/bash\necho "label $*" >>"%s"\n' "${ASSIGN_LABEL_LOG:-$T/label.log}" >"$T/label"
chmod +x "$T/label"; export ASSIGN_LABEL_CMD=$T/label
export STATE_DIR=$T/state REPO=o/r MIGRATE_GH=$T/gh GHLOG=$T/gh.log BOARD_CONFIG=/nonexistent
chk "M1 before the run the PIN file is in place" '[ -f "$T/state/PIN/claude2" ] && [ ! -e "$T/state/ASSIGN/claude2" ]'
OUT=$(bash "$M" 2>&1)
chk "M2 PIN file moved to ASSIGN" '[ "$(cat "$T/state/ASSIGN/claude2")" = 20 ] && [ ! -e "$T/state/PIN/claude2" ]'
chk "M3 an ASSIGN file of the same worker wins" '[ "$(cat "$T/state/ASSIGN/claude3")" = 77 ] && [ ! -e "$T/state/PIN/claude3" ]'
chk "M4 PIN-UNTIL moved" '[ "$(cat "$T/state/ASSIGN-UNTIL/claude2")" = 5 ]'
chk "M4b PIN-SAVED moved (assign-worker --clear restores it)" '[ "$(cat "$T/state/ASSIGN-SAVED/claude6")" = 4079 ]'
chk "M5 old dirs gone" '[ ! -d "$T/state/PIN" ] && [ ! -d "$T/state/PIN-UNTIL" ] && [ ! -d "$T/state/PIN-SAVED" ]'
chk "M6 both open cards relabelled" '[ "$(grep -c "^issue edit .*--add-label assign-of-20 --remove-label pin-of-20" "$GHLOG")" = 2 ] && grep -q "^label create assign-of-20" "$GHLOG"'
: >"$GHLOG"; OUT=$(bash "$M" 2>&1)
chk "M7 second run is harmless (no file moves)" '! grep -q "^PIN" <<<"$OUT"'
# the router reads the retired dir until the move, the new dir wins
mkdir -p "$T/s2/PIN" "$T/s2/ASSIGN"; echo 20 >"$T/s2/PIN/w1"; echo 21 >"$T/s2/PIN/w2"; echo 30 >"$T/s2/ASSIGN/w1"
OUT=$(STATE_DIR=$T/s2 python3 -I - "$D" <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("r", sys.argv[1] + "/tools/route-cards-to-workers")
sys.path.insert(0, sys.argv[1] + "/tools")
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("r", l)); l.exec_module(m)
print(sorted(m.read_assigns().items()))
print(m.assign_card({"number": 5, "labels": ["pin-of-9"]}, 9), m.assign_card({"number": 5, "labels": ["assign-of-9"]}, 9), m.assign_card({"number": 5, "labels": []}, 9))
PY
)
WANT="[('w1', 30), ('w2', 21)]"
chk "R1 router reads PIN and ASSIGN, ASSIGN wins" '[ "$(sed -n 1p <<<"$OUT")" = "$WANT" ]'
chk "R2 assign_card takes both labels" '[ "$(sed -n 2p <<<"$OUT")" = "True True False" ]'
echo "passed $P failed $F"; [ "$F" = 0 ]
