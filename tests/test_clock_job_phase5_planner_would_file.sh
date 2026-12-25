#!/bin/bash
# Test (#3075, part of #1728): the clock user job phase5-planner-would-file.
# Switch not shadow: no unit. Shadow: one transient unit capped at
# 300 s (the manifest timeout 10 s covers only the launcher) whose command makes the would-file, then runs the check.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs-fast.d/phase5-planner-would-file
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home" "$T/st/cutover"
printf '#!/bin/bash\necho "$@" >>"$STUB_ARGS"\n' >"$T/sdr"
printf '#!/bin/bash\nexit 3\n' >"$T/sc"
chmod +x "$T/sdr" "$T/sc"
[ -x "$J" ] && bash -n "$J" && ok executable || no executable
sed -n 2p "$J" | grep -q '^# Clock user job (#' && ok header || no header
python3 -I -c 'import json,sys; assert json.load(open(sys.argv[1]))=={"every":1,"timeout":10}' \
  "$J.json" && ok manifest || no manifest
run() { HOME=$T/home STATE=$T/st STUB_ARGS=$T/args \
  SYSTEMD_RUN=$T/sdr SYSTEMCTL=$T/sc "$J" >/dev/null 2>&1; }
echo old >"$T/st/cutover/builds"; run; rc=$?
[ $rc = 0 ] && [ ! -e "$T/args" ] && ok "old: no unit" || no "old: ran (rc $rc)"
echo shadow >"$T/st/cutover/builds"; run; rc=$?
a=$(cat "$T/args" 2>/dev/null)
case $a in *"--unit=clock-planner-would-file-run"*"RuntimeMaxSec=300 "*"planner-would-file;"*"planner_inputs.py check"*) \
  ok "shadow: unit, cap 300, would-file then check";; *) no "args: $a (rc $rc)";; esac
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
