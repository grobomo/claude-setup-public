#!/bin/bash
# Test (#2525): sweep-needs-you runs as a clock job
# (every 4 ticks), not as its own timer.
cd "$(dirname "$0")/.." || exit 1
J=modules/clock/user-jobs.d
C=modules/claude/continuous-work
fail=0
ok() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; fail=1; fi; }
ok "job is executable" "[ -x $J/sweep-needs-you ]"
ok "bash syntax" "bash -n $J/sweep-needs-you"
ok "job execs the real script" "grep -q 'exec python3 -I .*sweep-needs-you.py' $J/sweep-needs-you && [ -f $C/sweep-needs-you.py ]"
ok "manifest: every 4, timeout 30, memory_max 300M (kept for #2564 fold test)" "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(m!={\"every\":4,\"timeout\":30,\"memory_max\":\"300M\"})' $J/sweep-needs-you.json"
ok "old unit pair deleted" "[ ! -e $C/sweep-needs-you.service ] && [ ! -e $C/sweep-needs-you.timer ]"
ok "installer no longer copies or enables it" "! grep -q 'for n in .*sweep-needs-you' $C/install-continuous-work.sh"
ok "job sets PATH and GH like the old unit" "grep -q '^export PATH=' $J/sweep-needs-you && grep -q 'GH=' $J/sweep-needs-you"
ok "job loads comms-app.env" "grep -q comms-app.env $J/sweep-needs-you"
ok "retired line sweep-needs-you" "grep -qx 'sweep-needs-you cleanups.timer 2525' $C/retired-units.d/sweep-needs-you"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf '#!/bin/sh\necho "[]"\n' > "$T/gh"; chmod +x "$T/gh"
ok "real --dry-run in a fake env (fake gh)" "env -i PATH=/usr/bin:/bin GH=$T/gh HOME=$T STATE_DIR=$T ROUTE_FLAGS=$T/f python3 -I $C/sweep-needs-you.py --dry-run | grep -q 'sweep-needs-you: 0 card'"
F=$T/fake; printf '#!/bin/sh\nprintf "%%s|" "$MEMORY_MAX" "$@" > %s/argv\n' "$T" > "$F"; chmod +x "$F"
mkdir -p "$T/j/user-jobs.d"; cp $J/sweep-needs-you "$T/j/user-jobs.d/"; cp "$F" "$T/j/start-detached-job"
ok "no argument: detached, NAME 900, MEMORY_MAX 300M" "bash $T/j/user-jobs.d/sweep-needs-you && grep -q '^300M|sweep-needs-you|900|/bin/bash|.*--run|' $T/argv"
exit $fail
