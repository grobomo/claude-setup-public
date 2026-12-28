#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings use the vars
# #3780 (part of #1728): a wiki/queue/*.steps step that runs the login
# script or its root wrapper waits up to LOGIN_WAIT_S per user, so its
# card needs '# limit N' with N*60 >= users*wait + 120 (the gsu step
# default is 10 min, which cut the 3382 run off). Also: the 3382 plan
# puts '$ gsu-limit N' right before its '$ gsu-check' step.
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
  # a run step: first word is the login script or the wrapper (a
  # gsu-file line only pins a file, it runs nothing)
  awk '!/^#/ && $1 ~ /\/(login-claude-with-setup-token|renew-claude-logins-root)\.sh$/' "$f" | grep -q . || continue
  n=$((n+1)); b=${f#"$D"/}
  lim=$(sed -n 's/^# limit \([0-9]*\)$/\1/p' "$f" | tail -1)
  ok "$b: '# limit ${lim:-none}' min >= $need s" '[ -n "$lim" ] && [ $((lim * 60)) -ge "$need" ]'
done
ok "found at least one login step ($n)" '[ "$n" -ge 1 ]'
# plan 3382 from a throwaway repo holding this tree's files
for x in board sec gh; do printf '#!/bin/sh\n' > "$T/$x"; chmod +x "$T/$x"; done
S=wiki/queue/3382.steps R=$T/r
mkdir -p "$R"
for f in $S wiki/queue/allowlist.txt wiki/queue/allowlist.d/*.txt $(awk '$1=="gsu-file"{print $2}' "$D/$S"); do
  mkdir -p "$R/$(dirname "$f")"; (cd "$D" && cp -p "$f" "$R/$f")
done
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
git init -q --bare "$T/r.git"
git -C "$R" init -q -b main && git -C "$R" remote add origin "$T/r.git"
git -C "$R" add -A && git -C "$R" commit -qm base
git -C "$R" push -q origin HEAD:main && git -C "$R" fetch -q
out=$(APPROVAL_QUEUE_TEST=1 PLANS_DIR=$T/plans STATE_DIR=$T/state \
  REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board SECRETARY_CMD=$T/sec \
  GH=$T/gh REPO=OWNER/NAME "$D/tools/approval-queue" plan 3382 2>&1); rc=$?
ok "plan 3382 builds (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$out" | tail -5
lim=$(sed -n 's/^# limit \([0-9]*\)$/\1/p' "$D/$S" | tail -1)
# step-kind lines as run_steps in claude-sudo-window.sh counts them
k='^\$ gsu-\(run\|run-private\|ask\|pause\|check\|if-ok\|if-fail\|limit\|totp\) '
next=$(printf '%s\n' "$out" | grep "$k" | grep -A1 -x "\\\$ gsu-limit ${lim:-x}" | sed -n 2p)
ok "'\$ gsu-limit ${lim:-none}' then the gsu-check step" '[[ $next == "\$ gsu-check "* ]]'
[ "$fails" = 0 ] && echo "PASS" || echo "FAIL: $fails"
exit $((fails > 0))
