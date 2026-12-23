#!/bin/bash
# Test modules/pain/sensors/producer-heartbeat (#2301).
S="$(cd "$(dirname "$0")/.." && pwd)/modules/pain/sensors/producer-heartbeat"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
run() { # name want env...
  local name=$1 want=$2; shift 2
  env -u PAIN_HEARTBEAT_FILE -u PAIN_HEARTBEAT_MAX_MIN "$@" "$S" >/dev/null 2>&1
  local got=$?
  if [ "$got" != "$want" ]; then echo "FAIL $name: want $want got $got"; fail=1; else echo "ok $name"; fi
}
touch "$T/fresh"
touch -d '30 minutes ago' "$T/old"
touch -d '5 minutes ago' "$T/five"
run fresh 0 PAIN_HEARTBEAT_FILE="$T/fresh"
run old-default 2 PAIN_HEARTBEAT_FILE="$T/old"
run old-within-setting 0 PAIN_HEARTBEAT_FILE="$T/old" PAIN_HEARTBEAT_MAX_MIN=60
run five-under-default 0 PAIN_HEARTBEAT_FILE="$T/five"
run five-over-setting 2 PAIN_HEARTBEAT_FILE="$T/five" PAIN_HEARTBEAT_MAX_MIN=3
run missing-file 1 PAIN_HEARTBEAT_FILE="$T/none"
run unset-env 1
run bad-setting 1 PAIN_HEARTBEAT_FILE="$T/fresh" PAIN_HEARTBEAT_MAX_MIN=abc
python3 -I "$(dirname "$S")/../../../tests/pain/test_sensor_pairing.py" >/dev/null 2>&1 || { echo "FAIL pairing"; fail=1; }
exit $fail
