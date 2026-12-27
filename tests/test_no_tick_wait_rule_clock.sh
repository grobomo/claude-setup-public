#!/usr/bin/env bash
# Each clock README names decision 0247: a job others wait on
# runs from the 1-min lane or on an event (#3539, part of #1728).
set -u
cd "$(dirname "$0")/.." || exit 1
fail=0
for f in modules/clock/README.md \
  modules/clock/user-jobs.d/README.md \
  modules/clock/user-jobs-fast.d/README.md; do
  grep '0247' "$f" | grep 'others wait on' \
    | grep '1-min lane' | grep -q 'on an event' \
    || { echo "FAIL: $f lacks the 0247 pacing line"; fail=1; }
done
[ "$fail" = 0 ] && echo "PASS: three clock READMEs name the 0247 pacing rule"
exit "$fail"
