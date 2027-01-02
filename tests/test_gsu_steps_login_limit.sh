#!/bin/bash
# #3849 (part of #1728): a steps file whose step runs the login script
# or its root wrapper needs a '# limit N' line ABOVE that step (the
# queue turns it into "$ gsu-limit N" before the step; the default
# 10 min cut the 3382 run off). test_queue_login_step_limit.sh checks
# the size of N; this checks the line exists and comes first.
# Usage: test_gsu_steps_login_limit.sh [STEPS_FILE...] (default: all)
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
[ $# -gt 0 ] || set -- "$D"/wiki/queue/*.steps
fails=0; n=0
for f in "$@"; do
  [ -f "$f" ] || continue
  # first run step of a login script (a gsu-file line only pins it)
  first=$(awk '!/^#/ && !/^gsu-file / && $1 ~ /\/(login-claude-with-setup-token|renew-claude-logins-root)\.sh$/ { print NR; exit }' "$f")
  [ -n "$first" ] || continue
  n=$((n+1))
  lim=$(awk '/^# limit [0-9]+$/ { print NR; exit }' "$f")
  if [ -n "$lim" ] && [ "$lim" -lt "$first" ]; then echo "ok: $f"
  else echo "FAIL: $f: no '# limit N' above line $first"; fails=$((fails+1)); fi
done
# #4928: the live queue may hold no login step (all retired): no count
# assert on live data. The fixture proves the match itself works.
fx="$D/tests/fixtures/login-step.steps"
[ "$(awk '!/^#/ && !/^gsu-file / && $1 ~ /\/(login-claude-with-setup-token|renew-claude-logins-root)\.sh$/ { print NR; exit }' "$fx")" = 4 ] || { echo "FAIL: fixture login step not matched"; fails=$((fails+1)); }
[ "$fails" = 0 ] && echo PASS
exit $((fails > 0))
