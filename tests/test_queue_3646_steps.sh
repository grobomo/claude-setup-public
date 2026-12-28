#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings use the vars
# wiki/queue/3646.steps (#3646, part of #1728): the enabler is pinned at
# its repo sha256, the one command is allowlisted, the card needs 3416,
# approval-queue builds the plan (3416 first) and refuses a wrong sha.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
S=wiki/queue/3646.steps
A=wiki/queue/allowlist.d/3646.txt
E=modules/pain/enable-pain-scorer.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
for x in board sec gh; do printf '#!/bin/sh\n' > "$T/$x"; chmod +x "$T/$x"; done
plan() {  # ARGS: 1-2 card numbers, split
  local ARGS=${ARGS:-3646}
  local R=$T/$1 f; mkdir -p "$R"
  for f in $S wiki/queue/3416.steps wiki/queue/allowlist.txt \
      wiki/queue/allowlist.d/*.txt \
      $(awk '$1=="gsu-file"{print $2}' "$D/$S" "$D/wiki/queue/3416.steps"); do
    mkdir -p "$R/$(dirname "$f")"; (cd "$D" && cp -p "$f" "$R/$f")
  done
  [ -n "${EDIT:-}" ] && (cd "$R" && eval "$EDIT")
  git init -q --bare "$T/$1.git"
  git -C "$R" init -q -b main && git -C "$R" remote add origin "$T/$1.git"
  git -C "$R" add -A && git -C "$R" commit -qm base
  git -C "$R" push -q origin HEAD:main && git -C "$R" fetch -q
  # shellcheck disable=SC2086
  APPROVAL_QUEUE_TEST=1 PLANS_DIR=$T/$1.plans STATE_DIR=$T/$1.state \
    REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board SECRETARY_CMD=$T/sec \
    GH=$T/gh REPO=OWNER/NAME "$D/tools/approval-queue" plan ${ARGS:-3646} 2>&1
}
first=$(head -1 "$D/$S")
ok "first line is a comment" '[ "${first#\# }" != "$first" ]'
ok "Check part names the timer" 'printf %s "$first" | grep -q "Check:.*pain-scorer.timer enabled"'
ok "Undo part names the disable" 'printf %s "$first" | grep -q "Undo:.*systemctl disable --now pain-scorer.timer"'
ok "needs 3416" 'grep -qx "# needs: 3416" "$D/$S"'
ok "one gsu-file line" '[ "$(grep -c "^gsu-file " "$D/$S")" = 1 ]'
sha=$(sha256sum "$D/$E" | cut -d" " -f1)
ok "enabler pinned at its own hash" 'grep -qx "gsu-file $E /opt/claude-setup/$E $sha" "$D/$S"'
ok "one command line, the pinned enabler" '[ "$(grep -v "^#\|^gsu-file " "$D/$S")" = "/opt/claude-setup/$E" ]'
ok "command allowlisted" 'grep -qxF "/opt/claude-setup/$E" "$D/$A"'
out=$(plan good); rc=$?
ok "plan 3646 builds (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$out" | tail -5
out=$(ARGS="3416 3646" plan both); rc=$?
ok "plan 3416 3646 builds (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$out" | tail -5
a=$(printf '%s\n' "$out" | grep -n '3416' | head -1 | cut -d: -f1)
b=$(printf '%s\n' "$out" | grep -n '3646' | head -1 | cut -d: -f1)
ok "3416 section first (lines $a, $b)" '[ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ]'
o=$(EDIT='sed -i "s/ [0-9a-f]\{64\}$/ 0000000000000000000000000000000000000000000000000000000000000000/" $S' plan badsha); rc=$?
ok "plan fails with a wrong pinned sha (rc $rc)" '[ $rc != 0 ]'
[ "$fails" = 0 ] && echo "PASS" || echo "FAIL: $fails"
exit $((fails > 0))
