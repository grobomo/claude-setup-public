#!/bin/bash
# shellcheck disable=SC2016  # eval strings use the vars
# #3780 (part of #1728): a wiki/queue/*.steps step that runs the login
# script or its root wrapper waits up to LOGIN_WAIT_S per user, so its
# card needs '# limit N' with N*60 >= users*wait + 120 (the gsu step
# default is 10 min, which cut the 3382 run off). The plan order
# check (gsu-limit right before gsu-check) is in test_queue_3382_steps.sh.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
M=modules/claude/second-claude-user
L=$M/login-claude-with-setup-token.sh
W=$M/renew-claude-logins-root.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
wait_s=$(sed -n 's/^WAIT=\${LOGIN_WAIT_S:-\([0-9]*\)}$/\1/p' "$D/$L")
users=$(grep -m1 '^for u in .*; do$' "$D/$W" | sed 's/^for u in //;s/; do$//' | wc -w)
ok "read LOGIN_WAIT_S default ($wait_s)" '[ -n "$wait_s" ]'
ok "read user count ($users)" '[ "$users" -gt 0 ]'
need=$(( users * ${wait_s:-0} + 120 ))
n=0
for f in "$D"/wiki/queue/*.steps; do
  [ -f "$f" ] || continue
  # a run step: first word is the login script or the wrapper (a
  # gsu-file line only pins a file, it runs nothing)
  awk '!/^#/ && $1 ~ /\/(login-claude-with-setup-token|renew-claude-logins-root)\.sh$/' "$f" | grep -q . || continue
  n=$((n+1)); b=${f#"$D"/}
  lim=$(sed -n 's/^# limit \([0-9]*\)$/\1/p' "$f" | tail -1)
  ok "$b: '# limit ${lim:-none}' min >= $need s" '[ -n "$lim" ] && [ $((lim * 60)) -ge "$need" ]'
done
# #4928: no count assert on live data (all login steps may be retired);
# the fixture proves the match and the limit read work.
# shellcheck disable=SC2034  # used in the eval strings
fx=$D/tests/fixtures/login-step.steps
ok "fixture login step matches" 'awk '"'"'!/^#/ && $1 ~ /\/(login-claude-with-setup-token|renew-claude-logins-root)\.sh$/'"'"' "$fx" | grep -q .'
ok "fixture limit read" '[ "$(sed -n "s/^# limit \([0-9]*\)\$/\1/p" "$fx")" = 25 ]'
[ "$fails" = 0 ] && echo "PASS" || echo "FAIL: $fails"
exit $((fails > 0))
