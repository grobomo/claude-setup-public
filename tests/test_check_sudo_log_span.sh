#!/bin/bash
# #4070: check-sudo-log-span alarms under 24 h, quiet at 30 h, logs a skip.
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/modules/monitoring/check-sudo-log-span
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cat > "$T/ml" <<EOS
#!/bin/bash
echo "\$*" >> "$T/calls"
EOS
chmod +x "$T/ml"
export MASTER_LOG_CMD=$T/ml
fail=0
run() { # name hours-old-of-oldest expect-rc expect-text
  rm -rf "$T/d" "$T/calls"; mkdir "$T/d"
  touch "$T/d/sudo.log"
  if [ "$2" != none ]; then touch -d "$2 hours ago" "$T/d/sudo.log.1"; fi
  [ "$2" = none ] && rm -f "$T/d/sudo.log"
  SUDO_LOG_GLOB="$T/d/sudo.log*" bash "$S" >/dev/null; rc=$?
  [ $rc = "$3" ] || { echo "FAIL: $1 rc=$rc want $3"; fail=1; }
  if [ -n "$4" ]; then grep -q -- "$4" "$T/calls" 2>/dev/null || { echo "FAIL: $1 no '$4' call"; fail=1; }
  else [ ! -s "$T/calls" ] || { echo "FAIL: $1 should be quiet"; fail=1; }; fi
}
run "7h alarms" 7 2 "sudo-log.span 2"
run "30h quiet" 30 0 ""
run "single file alarms" 0 2 "sudo-log.span 2"
run "missing logs skip" none 0 "check.skip 1"
[ $fail = 0 ] && echo "ok: check-sudo-log-span"
exit $fail
