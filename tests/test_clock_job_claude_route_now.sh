#!/bin/bash
# Test for the clock fast-lane job claude-route-now (#2609): manifest every 1
# with a timeout inside the lane budget, the job loads claude-wake.env as
# KEY=VALUE (never sourced), caps the pass, runs route-if-run-ended once;
# old units gone, retired, and not installed.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs-fast.d"}
CW=$D/modules/claude/continuous-work
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 1, timeout <=160, no at" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m[\"every\"]==1 and m[\"timeout\"]<=160 and \"at\" not in m else 1)' '$J/claude-route-now.json'"
chk "job is executable" "[ -x '$J/claude-route-now' ]"
chk "line 2 names the card" "sed -n 2p '$J/claude-route-now' | grep -q '^# Clock user job (#[0-9]*): '"
chk "no loop or sleep around the pass" "! grep -Eq '^[[:space:]]*(for|sleep)' '$J/claude-route-now'"
chk "cap below manifest timeout" "c=\$(grep -o 'ROUTE_NOW_CAP:-[0-9]*' '$J/claude-route-now' | cut -d- -f2); [ \"\$c\" -lt 160 ]"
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
  "ROUTE_NOW_ENV='$T/wake.env' '$K' && [ \"\$(cat '$T/calls')\" = 'ran 1 a b \$(touch $T/pwned)' ]"
chk "env file is not executed" "[ ! -e '$T/pwned' ]"
chk "no env file -> still runs (router stays off)" \
  "rm -f '$T/calls'; ROUTE_NOW_ENV='$T/none' '$K' && [ \"\$(cat '$T/calls')\" = 'ran None None' ]"
chk "router rc passes through" "ROUTE_NOW_ENV='$T/none' RC=3 '$K'; [ \$? = 3 ]"
printf 'import time\ntime.sleep(30)\n' > "$R/tools/route-if-run-ended"
chk "cap stops a long pass" "s=\$(date +%s); ROUTE_NOW_ENV='$T/none' ROUTE_NOW_CAP=1 '$K'; rc=\$?; [ \$rc = 124 ] && [ \$((\$(date +%s)-s)) -lt 10 ]"
echo "$P passed, $F failed"; [ "$F" = 0 ]
