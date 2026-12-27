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
BATCH=beef567 NOTDEP=cafe890
# stub git: on origin/main: GOOD, BATCH, NOTDEP; under the deployed head
# (abc1234): GOOD and BATCH only (BATCH went out in a batch deploy)
cat >"$T/git" <<S
#!/bin/bash
case "\$4" in
  origin/main) case "\$3" in $GOOD|$BATCH|$NOTDEP) exit 0;; esac;;
  abc1234) case "\$3" in $GOOD|$BATCH) exit 0;; esac;;
esac
exit 1
S
chmod +x "$T/git"
export CLAIM_GATE_GIT=$T/git
printf "%s\n" "2026-12-27 08:00:00 deployed 0000000 -> 1111111" "2026-12-27 09:00:00 deployed 1111111 -> abc1234" >"$STATE_DIR/deploy-main.log"
# stub list-timers: the next follow-up run is 10:05
printf '#!/bin/bash\necho "Sun 2026-12-27 10:05:00 UTC 3min left x ago follow-up.timer follow-up.service"\n' >"$T/lt"; chmod +x "$T/lt"
export CLAIM_GATE_TIMERS_CMD=$T/lt
rec() { printf 'card=1\nclaim=c\ncheck=true\ndue=%s\nposted=0\nsha=%s\n' "$2" "$3" >"$FOLLOWUP_DIR/$1.rec"; }
rec fu-good 2026-12-27T10:30:00Z $GOOD
rec fu-bad 2026-12-27T10:30:00Z $BAD
rec fu-early 2026-12-27T10:00:00Z $GOOD
rec fu-nodeploy 2026-12-27T10:30:00Z $NOTDEP
rec fu-batch 2026-12-27T10:30:00Z $BATCH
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
check "sha not under the deployed head refused" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'not deployed'"
out=$(gate "$M" "ETA 10:30 fu-batch")
check "sha under the head, not the head (batch): allowed" "[ \$? -eq 0 ]"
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
