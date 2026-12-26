#!/bin/bash
# Test modules/pain/sensors/detached-job-stale (#3311).
S="$(cd "$(dirname "$0")/.." && pwd)/modules/pain/sensors/detached-job-stale"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/j" "$T/s"; fail=0
chk() { # name want [outgrep]
  out=$(PAIN_JOBS_DIR="$T/j" PAIN_STATE_DIR="$T/s" "$S" 2>&1); got=$?
  if [ "$got" != "$2" ]; then echo "FAIL $1: want $2 got $got"; fail=1
  elif [ -n "$3" ] && ! grep -q "$3" <<<"$out"; then echo "FAIL $1: output lacks $3: $out"; fail=1
  else echo "ok $1"; fi
}
echo '{"every": 2, "timeout": 60}' > "$T/j/alpha.json"
echo '{"every": 1}' > "$T/j/beta.json"
echo '{"every": 1}' > "$T/j/nolast.json"
echo 'rc=0 time=2026-01-01T00:00:00Z' > "$T/s/alpha.last"
echo 'rc=0 time=2026-01-01T00:00:00Z' > "$T/s/beta.last"
touch -d '80 minutes ago' "$T/s/alpha.last"   # limit 3*2*15=90
touch -d '40 minutes ago' "$T/s/beta.last"    # limit 45
chk fresh 0
touch -d '100 minutes ago' "$T/s/alpha.last"
chk stale-names-job 2 alpha
touch -d '10 minutes ago' "$T/s/alpha.last"; touch -d '50 minutes ago' "$T/s/beta.last"
chk stale-other-job 2 beta
chk no-last-skipped-not-named 2 beta
if PAIN_JOBS_DIR="$T/j" PAIN_STATE_DIR="$T/s" "$S" | grep -q nolast; then echo "FAIL nolast named"; fail=1; fi
env -u PAIN_JOBS_DIR "$S" >/dev/null 2>&1; [ $? = 1 ] && echo "ok unset-env" || { echo "FAIL unset-env"; fail=1; }
PAIN_JOBS_DIR="$T/j" PAIN_STATE_DIR="$T/s" PAIN_TICK_MIN=x "$S" >/dev/null 2>&1; [ $? = 1 ] && echo "ok bad-tick" || { echo "FAIL bad-tick"; fail=1; }
python3 -I "$(dirname "$S")/../../../tests/pain/test_sensor_pairing.py" >/dev/null 2>&1 || { echo "FAIL pairing"; fail=1; }
exit $fail
