#!/bin/bash
# Test (#2528): queue-ask runs as a clock user job,
# its old timer is gone and retired.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs.d
C=$R/modules/claude/continuous-work
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ -x "$J/queue-ask" ] && ok "job executable" \
  || no "job missing or not executable"
bash -n "$J/queue-ask" && ok "job syntax" \
  || no "job syntax"
grep -q 'continuous-work/run-queue-ask.sh' \
  "$J/queue-ask" && ok "job runs wrapper" \
  || no "job does not run run-queue-ask.sh"
if python3 -I - "$J/queue-ask.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
assert m["every"] == 1, m
assert m["timeout"] == 240, m
assert "at" not in m, m
PY
then ok "manifest every=1 timeout=240"
else no "manifest missing or wrong"; fi
for u in timer service; do
  [ ! -e "$C/queue-ask.$u" ] \
    && ok "queue-ask.$u removed" \
    || no "queue-ask.$u still there"
done
grep -qx 'queue-ask cleanups.timer 2528' \
  "$C/retired-units.d/queue-ask" && ok "retired" \
  || no "not in retired-units.d"
sed -n '/^  for n in/p' \
  "$C/install-continuous-work.sh" \
  | grep -qw queue-ask \
  && no "installer still installs it" \
  || ok "installer skips the old unit"
# the job really execs the wrapper (stub env)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf "import sys\nopen(\"%s/called\",\"a\").write(\" \".join(sys.argv[1:]))\n" \
  "$T" > "$T/aq"; chmod +x "$T/aq"
printf '#!/bin/sh\nexit 0\n' > "$T/sec"
chmod +x "$T/sec"
echo 'REPO=o/r' > "$T/board.env"
APPROVAL_QUEUE_CMD=$T/aq SECRETARY=$T/sec \
  BOARD_CONFIG=$T/board.env STATE_DIR=$T/st \
  "$J/queue-ask" >/dev/null 2>&1
grep -q queue-ask "$T/called" 2>/dev/null \
  && ok "job calls approval-queue queue-ask" \
  || no "job did not call queue-ask"
[ $fail = 0 ] && echo "PASS" || echo "FAILED"
exit $fail
