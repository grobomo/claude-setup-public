#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings use the vars
# wiki/queue/3462.steps (#3462, part of #1728): the sudo window script is
# pinned by the sha256 of the file in the repo and lands as a NEW file
# (.new) that a root swap script renames over the installed one; nothing
# writes into the old file; Check greps the #3450 marker; Undo exists;
# every command is allowlisted; approval-queue builds the plan and
# refuses a changed byte.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
S=wiki/queue/3462.steps
A=wiki/queue/allowlist.d/3462.txt
I=modules/pain/install-pain-scorer.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
for x in board sec gh; do printf '#!/bin/sh\n' > "$T/$x"; chmod +x "$T/$x"; done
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
  APPROVAL_QUEUE_TEST=1 PLANS_DIR=$T/$1.plans STATE_DIR=$T/$1.state \
    REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board SECRETARY_CMD=$T/sec \
    GH=$T/gh REPO=OWNER/NAME "$D/tools/approval-queue" plan 3462 2>&1
}
W=modules/claude/gsu-run
BIN=/usr/local/sbin/claude-sudo-window
SW=$W/swap-claude-sudo-window.sh
out=$(plan good); rc=$?
ok "plan builds (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$out" | tail -5
ok "window script pinned by sha of the repo file" 'grep -q "^gsu-file $W/claude-sudo-window.sh $BIN.new $(sha256sum "$D/$W/claude-sudo-window.sh" | cut -d" " -f1)$" "$D/$S"'
ok "swap script pinned by sha of the repo file" 'grep -q "^gsu-file $SW /opt/claude-setup/$SW $(sha256sum "$D/$SW" | cut -d" " -f1)$" "$D/$S"'
ok "no step installs straight onto the old file" '! grep -Eq "^gsu-file [^ ]+ $BIN [0-9a-f]" "$D/$S"'
ok "swap renames and never redirects into the old file" 'grep -q "^mv -f \"\$BIN.new\" \"\$BIN\"$" "$D/$SW" && ! grep -Eq ">>? *\"?\\\$BIN\"?( |$)|tee|dd |cat .*> " "$D/$SW"'
ok "swap keeps the old copy" 'grep -q "cp -p \"\$BIN\" \"\$BIN.old\"" "$D/$SW"'
ok "Check greps the marker in the installed copy" 'grep -q "Check: grep .USER ACTION REQUIRED. $BIN" "$D/$S"'
ok "marker is in the pinned file" 'grep -q "USER ACTION REQUIRED" "$D/$W/claude-sudo-window.sh"'
ok "Undo names the rename back" 'grep -q "Undo: mv -f $BIN.old $BIN" "$D/$S"'
while read -r c; do
  ok "command allowlisted: $c" 'grep -qxF "${c%% *}" "$D/$A"'
done < <(grep -v '^#' "$D/$S" | grep -v '^gsu-file ' | grep .)
o=$(EDIT='sed -i "0,/ [0-9a-f]\{64\}$/s// 0000000000000000000000000000000000000000000000000000000000000000/" $S' plan badsha); rc=$?
ok "plan fails with a wrong pinned sha (rc $rc)" '[ $rc != 0 ]'
o=$(EDIT='echo "# x" >> $W/claude-sudo-window.sh' plan flipped); rc=$?
ok "plan fails when the window file changes a byte (rc $rc)" '[ $rc != 0 ]'
[ "$fails" = 0 ] && echo "PASS" || echo "FAIL: $fails"
exit $((fails > 0))
