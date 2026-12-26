#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings use the vars
# wiki/queue/2728.steps (#2728, card MP of #1728): the plan builds,
# pins all five files at their hashes, runs the cgroup check before
# the root installer, and fails without the modules/runner/ prefix.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
S=wiki/queue/2728.steps
A=wiki/queue/allowlist.d/2728.txt
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
for x in board sec gh; do printf '#!/bin/sh\n' > "$T/$x"; chmod +x "$T/$x"; done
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
  APPROVAL_QUEUE_TEST=1 PLANS_DIR=$T/$1.plans STATE_DIR=$T/$1.state \
    REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board SECRETARY_CMD=$T/sec \
    GH=$T/gh REPO=OWNER/NAME "$D/tools/approval-queue" plan 2728 2>&1
}
out=$(plan good); rc=$?
ok "plan builds (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$out" | tail -5
ok "five gsu-file lines" '[ "$(grep -c "^gsu-file " "$D/$S")" = 5 ]'
for f in modules/runner/install-runner-units-root.sh \
    modules/runner/runner.service.draft modules/runner/runner.timer.draft \
    tests/live/check-runner-run-cgroup.sh tools/as-worker; do
  h=$(sha256sum "$D/$f" | cut -d' ' -f1)
  ok "$f pinned at its hash" 'grep -qx "gsu-file $f /opt/claude-setup/$f $h" "$D/$S"'
done
C=/opt/claude-setup/tests/live/check-runner-run-cgroup.sh
I=/opt/claude-setup/modules/runner/install-runner-units-root.sh
ok "both run lines are planned" 'printf "%s\n" "$out" | grep -q "check-runner-run-cgroup.sh claude claude2" && printf "%s\n" "$out" | grep -q "install-runner-units-root.sh claude"'
ok "run lines are the cgroup check, then the installer" '[ "$(grep "^/opt" "$D/$S")" = "$(printf "%s\n" "$C claude claude2" "$I claude")" ]'
o=$(EDIT='sed -i "/modules\/runner\/ /d" $A' plan noprefix); rc=$?
ok "plan fails without the modules/runner/ prefix (rc $rc)" '[ $rc != 0 ] && printf "%s\n" "$o" | grep -q "not under a file-prefix"' || printf '%s\n' "$o" | tail -3
[ "$fails" = 0 ] && echo "PASS" || echo "FAIL: $fails"
exit $((fails > 0))
