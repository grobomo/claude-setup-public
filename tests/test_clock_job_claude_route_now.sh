#!/bin/bash
# Test for the clock fast-lane job claude-route-now (#2609, #3053): manifest every 1
# with timeout <=10 (a launcher of a transient unit), the job loads claude-wake.env as
# KEY=VALUE (never sourced), caps the pass, runs route-if-run-ended once;
# old units gone, retired, and not installed.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs-fast.d"}
CW=$D/modules/claude/continuous-work
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
export CLOCK_STATE_DIR=$T/st0  # no case writes into the checkout
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 1, timeout <=10, no at" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m[\"every\"]==1 and m[\"timeout\"]<=10 and \"at\" not in m else 1)' '$J/claude-route-now.json'"
chk "job is executable" "[ -x '$J/claude-route-now' ]"
chk "line 2 names the card" "sed -n 2p '$J/claude-route-now' | grep -q '^# Clock user job (#[0-9]*): '"
chk "no loop or sleep around the pass" "! grep -Eq '^[[:space:]]*(for|sleep)' '$J/claude-route-now'"
chk "target exists" "[ -f '$D/tools/route-if-run-ended' ]"
chk "old units gone" "[ ! -e '$CW/claude-route-now.timer' ] && [ ! -e '$CW/claude-route-now.service' ]"
chk "old unit in retired-units.d" "grep -q '^claude-route-now clock 2609' '$CW/retired-units.d/claude-route-now'"
chk "installer loops no longer install it" "! grep -E '^ +for n in .*claude-route-now' '$CW/install-continuous-work.sh' | grep -q ."
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^claude-route-now'"
# Run the job against a copy whose route-if-run-ended only records its env.
R=$T/r; mkdir -p "$R/modules/clock/user-jobs-fast.d" "$R/tools"
cp "$J/claude-route-now" "$R/modules/clock/user-jobs-fast.d/"
cat > "$R/tools/route-if-run-ended" <<PY
import os, sys
open("$T/calls", "a").write("ran %s %s\\n" % (os.environ.get("ROUTE_ENABLED"), os.environ.get("ROUTE_X")))
sys.exit(int(os.environ.get("RC", "0")))
PY
# shellcheck disable=SC2016  # the $(...) must stay literal: it proves the env file is never run
printf '# comment\nROUTE_ENABLED=1\nROUTE_X="a b $(touch %s/pwned)"\nbad-key=1\n' "$T" > "$T/wake.env"
K=$R/modules/clock/user-jobs-fast.d/claude-route-now
chk "job runs the pass once with env loaded" \
  "ROUTE_NOW_ENV='$T/wake.env' '$K' --pass && [ \"\$(cat '$T/calls')\" = 'ran 1 a b \$(touch $T/pwned)' ]"
chk "env file is not executed" "[ ! -e '$T/pwned' ]"
chk "no env file -> still runs (router stays off)" \
  "rm -f '$T/calls'; ROUTE_NOW_ENV='$T/none' '$K' --pass && [ \"\$(cat '$T/calls')\" = 'ran None None' ]"
chk "router rc passes through" "ROUTE_NOW_ENV='$T/none' RC=3 '$K' --pass; [ \$? = 3 ]"
printf 'import time\ntime.sleep(30)\n' > "$R/tools/route-if-run-ended"
chk "cap stops a long pass (cut: exit 0, see #3584)" "s=\$(date +%s); ROUTE_NOW_ENV='$T/none' ROUTE_NOW_CAP=1 '$K' --pass; rc=\$?; [ \$rc = 0 ] && [ \$((\$(date +%s)-s)) -lt 10 ]"
# Launcher: fake systemctl/systemd-run; a marker file stands for "unit is active".
SC=$T/systemctl; SR=$T/systemd-run
printf '#!/bin/bash\n[ -e "%s/active" ]\n' "$T" > "$SC"
printf '#!/bin/bash\necho "$*" >> "%s/starts"; touch "%s/active"\n' "$T" "$T" > "$SR"
chmod +x "$SC" "$SR"
rm -f "$T/calls"
# shellcheck disable=SC2034  # used inside the eval strings below
L="env SYSTEMCTL=$SC SYSTEMD_RUN=$SR ROUTE_NOW_ENV=$T/none CLOCK_STATE_DIR=$T/st"
chk "first start: exit 0, one unit started" "\$L '$K' && [ \$(wc -l < '$T/starts') = 1 ] && grep -q -- '--unit=claude-route-now-pass' '$T/starts' && grep -q -- '--pass' '$T/starts'"
chk "unit gets RuntimeMaxSec backstop" "grep -q -- '--property=RuntimeMaxSec=300' '$T/starts'"
chk "pass cap (145) is below the RuntimeMaxSec backstop (300)" \
  "c=\$(grep -o 'ROUTE_NOW_CAP:-[0-9]*' '$J/claude-route-now' | grep -o '[0-9]*\$'); m=\$(grep -o 'ROUTE_NOW_MAX_SEC:-[0-9]*' '$J/claude-route-now' | grep -o '[0-9]*\$'); [ -n \"\$c\" ] && [ -n \"\$m\" ] && [ \$((c+10)) -lt \"\$m\" ]"
chk "second start: skipped, still running, exit 0, no 2nd unit" \
  "o=\$(\$L '$K'); rc=\$?; [ \$rc = 0 ] && echo \"\$o\" | grep -q 'skipped, still running' && [ \$(wc -l < '$T/starts') = 1 ]"
chk "launcher does not run the pass itself" "[ ! -e '$T/calls' ] || ! grep -q 'ran' '$T/calls'"
rm -f "$T/calls"; printf 'import sys\nsys.exit(0)\n' > "$R/tools/route-if-run-ended"
chk "pass writes JOB.last with rc and time" \
  "ROUTE_NOW_ENV='$T/none' CLOCK_STATE_DIR='$T/st' '$K' --pass && grep -Eq '^rc=0 time=[0-9]{4}-[0-9-]+T[0-9:]+Z\$' '$T/st/claude-route-now.last'"
chk "failed pass records its rc" \
  "printf 'import sys\nsys.exit(3)\n' > '$R/tools/route-if-run-ended'; ROUTE_NOW_ENV='$T/none' CLOCK_STATE_DIR='$T/st' '$K' --pass; grep -q '^rc=3 ' '$T/st/claude-route-now.last'"
chk "no state file written into the checkout" "[ ! -e '$D/state/claude-route-now.last' ]"
echo "$P passed, $F failed"; [ "$F" = 0 ]
