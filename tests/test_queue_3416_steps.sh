#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings use the vars
# wiki/queue/3416.steps (#3416, part of #1728): each gsu-file line carries
# the sha256 of that file in the repo, the installer is pinned, nothing
# enables or starts pain-scorer.timer, every command is allowlisted, and
# approval-queue builds the plan (and refuses a wrong sha).
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
S=wiki/queue/3416.steps
A=wiki/queue/allowlist.d/3416.txt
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
    GH=$T/gh REPO=OWNER/NAME "$D/tools/approval-queue" plan 3416 2>&1
}
out=$(plan good); rc=$?
ok "plan builds (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$out" | tail -5
n=0
while read -r kw src dest sha; do
  [ "$kw" = gsu-file ] || continue
  n=$((n+1))
  ok "$src pinned at its own hash" '[ "$(sha256sum "$D/$src" | cut -d" " -f1)" = "$sha" ]'
done < "$D/$S"
ok "seven files pinned (got $n)" '[ "$n" = 7 ]'
ok "installer is pinned" 'grep -q "^gsu-file $I /opt/claude-setup/$I [0-9a-f]\{64\}$" "$D/$S"'
ok "timer is never enabled or started" '! grep -v "^#" "$D/$S" | grep -Eq "enable|start|systemctl"'
while read -r c; do
  ok "command allowlisted: $c" 'grep -qxF "${c%% *}" "$D/$A"'
done < <(grep -v '^#' "$D/$S" | grep -v '^gsu-file ' | grep .)
ok "one command line" '[ "$(grep -vc "^#\|^gsu-file " "$D/$S")" = 1 ]'
o=$(EDIT='sed -i "0,/ [0-9a-f]\{64\}$/s// 0000000000000000000000000000000000000000000000000000000000000000/" $S' plan badsha); rc=$?
ok "plan fails with a wrong pinned sha (rc $rc)" '[ $rc != 0 ]'
[ "$fails" = 0 ] && echo "PASS" || echo "FAIL: $fails"
exit $((fails > 0))
