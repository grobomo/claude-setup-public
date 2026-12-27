#!/bin/bash
# Tests for the time-promise rule of the claim gate (#3564, part of #1728).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
export STATE_DIR=$T/state FOLLOWUP_DIR=$T/state/follow-up
mkdir -p "$FOLLOWUP_DIR"
export CLAIM_GATE_HOOK=$T/no-such-hook BREAK_GLASS_FILE=$T/bg
G=$ROOT/tools/claim-gate
gate() { printf '%s\n' "$2" | "$G" "$1" 2>&1; }
M="secretary say"
GOOD=abc1234def; BAD=bad9999
# stub git: only GOOD is an ancestor of origin/main
printf '#!/bin/bash\n[ "$3" = %s ] && exit 0\nexit 1\n' "$GOOD" >"$T/git"; chmod +x "$T/git"
export CLAIM_GATE_GIT=$T/git
echo "2026-12-27 09:00:00 deployed 1111111 -> abc1234" >"$STATE_DIR/deploy-main.log"
# stub list-timers: the next follow-up run is 10:05
printf '#!/bin/bash\necho "Sun 2026-12-27 10:05:00 UTC 3min left x ago follow-up.timer follow-up.service"\n' >"$T/lt"; chmod +x "$T/lt"
export CLAIM_GATE_TIMERS_CMD=$T/lt
rec() { printf 'card=1\nclaim=c\ncheck=true\ndue=%s\nposted=0\nsha=%s\n' "$2" "$3" >"$FOLLOWUP_DIR/$1.rec"; }
rec fu-good 2026-12-27T10:30:00Z $GOOD
rec fu-bad 2026-12-27T10:30:00Z $BAD
rec fu-early 2026-12-27T10:00:00Z $GOOD
rec fu-nodeploy 2026-12-27T10:30:00Z 9999999
printf 'card=1\ndue=2026-12-27T10:30:00Z\n' >"$FOLLOWUP_DIR/fu-nosha.rec"

out=$(gate "$M" "ETA 10:30")
check "ETA with no fu- id refused, names the record" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'no fu- record named'"
out=$(gate "$M" "ETA 10:30 see fu-bad")
check "sha not on main refused, names the sha" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'sha $BAD is not on origin/main'"
out=$(gate "$M" "ETA 10:30 see fu-good")
check "sha on main, deployed, due after next run: allowed" "[ \$? -eq 0 ]"
out=$(gate "$M" "ETA 10:30 see fu-early")
check "due before the next timer run refused" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'not after the next'"
out=$(gate "$M" "ETA 10:30 fu-nodeploy")
check "not in the deploy log refused" "[ \$? -eq 2 ]"
out=$(gate "$M" "ETA fu-nosha")
check "record without sha refused" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'no sha'"
out=$(gate "$M" "ETA fu-missing")
check "unknown record refused" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'record not found'"
for t in "Done by 14:00." "It ends within 20 min." "It should start soon." "It will start now."; do
  out=$(gate "$M" "$t")
  check "refused: $t" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'time promise'"
done
out=$(gate "secretary say --as L4 planner" "the pass ends within 25 s
Evidence: tools/secretary:1")
check "machine voice, 25 s: allowed" "[ \$? -eq 0 ]"
out=$(gate "secretary say --as router" "ETA 10:30")
check "router voice: allowed" "[ \$? -eq 0 ]"
out=$(gate "$M" "No promise here.")
check "plain post: allowed" "[ \$? -eq 0 ]"
printf 'reason: test\nexpires: %s\n' $(( $(date +%s) + 600 )) >"$T/bg"
out=$(gate "$M" "ETA 10:30")
check "break-glass lets it pass" "[ \$? -eq 0 ]"
check "break-glass logged" "grep -q 'break-glass used: claim_gate' '$STATE_DIR/break-glass.log'"
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
