#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2317  # eval strings use the vars
# wiki/queue/2728.steps (#2728, card MP of #1728): the plan builds,
# pins all six files at their hashes, installs the no-pam-session
# sudoers file before the cgroup check, runs the check before the
# root installer, and fails without the modules/runner/ prefix.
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
ok "six gsu-file lines" '[ "$(grep -c "^gsu-file " "$D/$S")" = 6 ]'
V=modules/runner/sudoers-runner-no-pam-session.draft
for f in modules/runner/install-runner-units-root.sh \
    modules/runner/runner.service.draft modules/runner/runner.timer.draft \
    modules/runner/sudoers-runner-no-pam-session.draft \
    tests/live/check-runner-run-cgroup.sh tools/as-worker; do
  h=$(sha256sum "$D/$f" | cut -d' ' -f1)
  dst=/opt/claude-setup/$f
  [ "$f" = "$V" ] && dst=/etc/sudoers.d/runner-no-pam-session
  ok "$f pinned at its hash" 'grep -qx "gsu-file $f $dst $h" "$D/$S"'
done
# visudo lives in sbin and CI images may lack it: skip, say so
# visudo.ws is the classic sudo's visudo when sudo-rs owns the visudo name:
# prefer it whenever it exists.
WS=${VISUDO_WS:-/usr/sbin/visudo.ws}   # override: tests only
if [ -x "$WS" ]; then VS=$WS
else VS=$(PATH="$PATH:/usr/sbin:/sbin" command -v visudo || true); fi
[ -x "$WS" ] && ok "visudo.ws is the visudo used for the draft check" '[ "$VS" = "$WS" ]'
if [ -n "$VS" ]; then
  # visudo -cf on a copy: exit 0 is the only pass. "out:" lines survive
  # run-local-tests' failure filter (it keeps FAIL and "out:" lines).
  vcheck() {
    local t; t=$(mktemp); cp "$1" "$t"; chmod 440 "$t"
    vo=$("$VS" -cf "$t" 2>&1); vr=$?; rm -f "$t"
    printf '%s\n' "$vo" | sed 's/^/       out: visudo: /'
  }
  vver=$("$VS" --version 2>&1 | head -1); echo "       out: visudo version: $vver"
  vcheck "$D/$V"
  if [ $vr -ne 0 ] && printf '%s' "$vver" | grep -qi "sudo-rs"; then
    echo "skip: visudo here is sudo-rs (rc $vr); it is not the sudo the draft targets, syntax unchecked"
  else
    ok "sudoers draft passes visudo -cf (rc $vr)" '[ $vr -eq 0 ]'
    # mutation: a misspelled option must fail visudo
    MV=$(mktemp); sed 's/!pam_session/!pam_sesion/' "$D/$V" > "$MV"
    vcheck "$MV"; rm -f "$MV"
    ok "mutation: misspelled option fails visudo" '[ $vr -ne 0 ]'
  fi
else
  echo "skip: visudo not installed; sudoers syntax unchecked"
fi
ok "sudoers draft: one Defaults> line, !pam_session, workers" '[ "$(grep -c "^Defaults>" "$D/$V")" = 1 ] && grep -Eq "^Defaults>claude2,claude3,claude4,claude5 !pam_session$" "$D/$V"'
# line number of the gsu-file step for the sudoers file vs the check
ln() { grep -n "$1" "${2:-$D/$S}" | head -1 | cut -d: -f1; }
ok "sudoers install comes before the cgroup check" '[ "$(ln "^gsu-file $V")" -lt "$(ln "^/opt.*check-runner-run-cgroup")" ]'
ok "installer runs after the cgroup check" '[ "$(ln "^/opt.*check-runner-run-cgroup")" -lt "$(ln "^/opt.*install-runner-units-root")" ]'
mv=$(mktemp); awk '/^gsu-file modules.runner.sudoers/{s=$0;next} {print} /^\/opt.*check-runner-run-cgroup/{print s}' "$D/$S" > "$mv"
ok "mutation: sudoers install moved after the check is caught" '[ "$(ln "^gsu-file $V" "$mv")" -gt "$(ln "^/opt.*check-runner-run-cgroup" "$mv")" ]'
rm -f "$mv"
C=/opt/claude-setup/tests/live/check-runner-run-cgroup.sh
I=/opt/claude-setup/modules/runner/install-runner-units-root.sh
ok "both run lines are planned" 'printf "%s\n" "$out" | grep -q "check-runner-run-cgroup.sh claude claude2" && printf "%s\n" "$out" | grep -q "install-runner-units-root.sh claude"'
ok "run lines are the cgroup check, then the installer" '[ "$(grep "^/opt" "$D/$S")" = "$(printf "%s\n" "$C claude claude2" "$I claude")" ]'
o=$(EDIT='sed -i "/modules\/runner\/ /d" $A' plan noprefix); rc=$?
ok "plan fails without the modules/runner/ prefix (rc $rc)" '[ $rc != 0 ] && printf "%s\n" "$o" | grep -q "not under a file-prefix"' || printf '%s\n' "$o" | tail -3
[ "$fails" = 0 ] && echo "PASS" || echo "FAIL: $fails"
exit $((fails > 0))
