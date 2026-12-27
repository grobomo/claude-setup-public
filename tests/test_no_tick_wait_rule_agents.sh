#!/usr/bin/env bash
# Each agent README names decision 0247: a job others wait on
# runs from the 1-min lane or on an event (#3554, part of #1728).
set -u
cd "$(dirname "$0")/.." || exit 1
fail=0
for f in modules/claude/gsu-run/README.md \
  modules/claude/alarm-agent/README.md \
  modules/review-agent/README.md; do
  grep '0247' "$f" | grep 'others wait on' \
    | grep '1-min lane' | grep -q 'on an event' \
    || { echo "FAIL: $f lacks the 0247 pacing line"; fail=1; }
  if grep -q -e 'within one tick' -e 'up to 15 min later' "$f"; then
    echo "FAIL: $f has old tick wording"; fail=1
  fi
done
[ "$fail" = 0 ] && echo "PASS: three agent READMEs name the 0247 pacing rule"
exit "$fail"
