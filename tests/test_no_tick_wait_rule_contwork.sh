#!/usr/bin/env bash
# Both continuous-work READMEs name decision 0247: a job others wait on
# runs from the 1-min lane or on an event; no "within one tick" or
# "up to 15 min later" wait wording (#3553, part of #1728).
set -u
cd "$(dirname "$0")/.." || exit 1
fail=0
for f in modules/claude/continuous-work/README.md \
  modules/claude/continuous-work/flow-actions/README.md; do
  grep '0247' "$f" | grep 'others wait on' \
    | grep '1-min lane' | grep -q 'on an event' \
    || { echo "FAIL: $f lacks the 0247 pacing line"; fail=1; }
  if grep -q -e 'within one tick' -e 'up to 15 min later' "$f"; then
    echo "FAIL: $f has tick-wait wording"; fail=1
  fi
done
[ "$fail" = 0 ] && echo "PASS: both continuous-work READMEs name the 0247 pacing rule"
exit "$fail"
