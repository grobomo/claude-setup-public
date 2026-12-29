#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings use the vars
# wiki/queue/3382.steps (#3382, card MP of #1728): the plan builds,
# pins all five files at their hashes, runs the cgroup check before
# the root installer, and fails without the modules/runner/ prefix.
# #3780: the plan puts gsu-limit right before the check.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
S=wiki/queue/3382.steps
A=wiki/queue/allowlist.d/3382.txt
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
for x in board sec gh; do printf '#!/bin/sh\n' > "$T/$x"; chmod +x "$T/$x"; done
printf "gsu-ask-check)\n" > "$T/win"  # fake window script (#3861)
# plan DIR: copy the steps, all allowlists and pinned files into a
# fresh repo DIR (after an optional edit hook), then build the plan.
plan() {
  local R=$T/$1 f; mkdir -p "$R"
  for f in $S wiki/queue/allowlist.txt wiki/queue/allowlist.d/*.txt \
      $(awk '$1=="gsu-file"{print $2}' "$D/$S"); do
    mkdir -p "$R/$(dirname "$f")"; (cd "$D" && cp -p "$f" "$R/$f")
  done
  [ -n "${EDIT:-}" ] && (cd "$R" && eval "$EDIT")
  git init -q --bare "$T/$1.git"
  git -C "$R" init -q -b main && git -C "$R" remote add origin "$T/$1.git"
  git -C "$R" add -A && git -C "$R" commit -qm base
  git -C "$R" push -q origin HEAD:main && git -C "$R" fetch -q
  APPROVAL_QUEUE_TEST=1 NOT_BEFORE_NOW=${NOW:-2026-12-31T00:00:00Z} GSU_WINDOW_BIN=$T/win PLANS_DIR=$T/$1.plans STATE_DIR=$T/$1.state \
    REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board SECRETARY_CMD=$T/sec \
    GH=$T/gh REPO=OWNER/NAME "$D/tools/approval-queue" plan 3382 2>&1
}
L=modules/claude/second-claude-user/login-claude-with-setup-token.sh
W=modules/claude/second-claude-user/renew-claude-logins-root.sh
out=$(plan good); rc=$?
ok "plan builds (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$out" | tail -5
# #3780: '$ gsu-limit N' (from '# limit N') is the step-kind line right
# before the gsu-check step (kinds as run_steps in claude-sudo-window.sh)
lim=$(sed -n 's/^# limit \([0-9]*\)$/\1/p' "$D/$S" | tail -1)
k='^\$ gsu-\(run\|run-private\|ask\|ask-check\|pause\|check\|if-ok\|if-fail\|limit\|totp\) '
next=$(printf '%s\n' "$out" | grep "$k" | grep -A1 -x "\\\$ gsu-limit ${lim:-x}" | sed -n 2p)
ok "'\$ gsu-limit ${lim:-none}' then the gsu-check step" '[[ $next == "\$ gsu-check "* || $next == "\$ gsu-ask-check "* ]]'
for f in $L $W; do
  h=$(sha256sum "$D/$f" | cut -d' ' -f1)
  ok "$f pinned at its own hash" 'grep -q "^gsu-file $f .* $h$" "$D/$S"'
done
ok "only the wrapper is run" '[ "$(grep -c "^/opt" "$D/$S")" = 1 ] && grep -qx "/opt/claude-setup/$W" "$D/$S"'
ok "wrapper is on the allowlist" 'grep -qx "/opt/claude-setup/$W" "$D/$A"'
for u in claude claude2; do
  ok "login runuser -l for $u" 'grep -q "runuser -l \"\$u\" -c \"\$S\"" "$D/$W" && grep -q "for u in claude claude2" "$D/$W"'
done
ok "both accounts get an auth status check" '[ "$(grep -c "for u in claude claude2" "$D/$W")" = 2 ] && grep -q "runuser -l \"\$u\" -c .claude auth status." "$D/$W"'
ok "auth status comes last" '[ "$(grep -n "auth status" "$D/$W" | tail -1 | cut -d: -f1)" -gt "$(grep -n "login-script\|-c \"\$S\"" "$D/$W" | tail -1 | cut -d: -f1)" ]'
o=$(EDIT='sed -i "s/^[0-9a-f]*$//;s/ [0-9a-f]\{64\}$/ 0000000000000000000000000000000000000000000000000000000000000000/" $S' plan badsha); rc=$?
ok "plan fails with a wrong pinned sha (rc $rc)" '[ $rc != 0 ]'
# #3861: a not-before line holds the card until the login day
ok "steps hold the not-before line" 'grep -qx "# not-before: 2026-12-30T06:00:00Z" "$D/$S"'
o=$(NOW=2026-12-29T00:00:00Z plan early); rc=$?
ok "before the date: #3382 is held, not planned (rc $rc)" '[ $rc != 0 ] && ! printf "%s\n" "$o" | grep -q "^## #3382"'
ok "after the date: #3382 stays in the plan" 'printf "%s\n" "$out" | grep -q "^## #3382" && ! printf "%s\n" "$out" | grep -q "^Held: #3382"'
[ "$fails" = 0 ] && echo "PASS" || echo "FAIL: $fails"
exit $((fails > 0))
