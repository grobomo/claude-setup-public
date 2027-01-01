#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings use the vars
# wiki/queue/1970.steps (#1970, part of #1728): the plan builds, pins
# the four deadman scripts at their hashes, runs them in order,
# holds no secret and fails with a wrong pinned sha.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
S=wiki/queue/1970.steps
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
# a needs-input card is held unless the window script knows gsu-ask-check;
# CI has no installed one, so give the tool a stub (#4732 RCA)
echo 'gsu-ask-check)' > "$T/window"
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
  APPROVAL_QUEUE_TEST=1 GSU_WINDOW_BIN=$T/window PLANS_DIR=$T/$1.plans STATE_DIR=$T/$1.state \
    REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board SECRETARY_CMD=$T/sec \
    GH=$T/gh REPO=OWNER/NAME "$D/tools/approval-queue" plan 1970 2>&1
}
M=modules/deadman
G=$M/write-deadman-config; I=$M/install-deadman-ping-key; W=$M/write-deadman-github-token; C=$M/copy-push-signing-key
out=$(plan good); rc=$?
ok "plan builds (rc $rc)" '[ $rc = 0 ]'
[ $rc = 0 ] || printf '%s\n' "$out" | sed 's/^/FAIL: plan: /' | tail -40
for f in $G $I $W $C; do
  h=$(sha256sum "$D/$f" | cut -d' ' -f1)
  ok "$f pinned at its own hash" 'grep -q "^gsu-file $f .* $h$" "$D/$S"'
  ok "$f in the plan" 'printf "%s\n" "$out" | grep -q "/opt/claude-setup/$f"'
done
ok "plan starts with a Summary, asks for no host" 'printf "%s\n" "$out" | grep -q "^Summary: " && ! printf "%s\n" "$out" | grep -qi "USER@HOST"'
run=$(grep -n '^/opt' "$D/$S" | sed 's/^\([0-9]*\):\/opt\/claude-setup\/modules\/deadman\/\([a-z-]*\).*/\2/' | tr '\n' ' ')
ok "run order: config, key, token, signing key" '[ "$run" = "write-deadman-config install-deadman-ping-key write-deadman-github-token copy-push-signing-key " ]'
ok "needs-input line for the token" 'grep -q "^# needs-input: .*token" "$D/$S"'
ok "no token or key text in the file" '! grep -qE "gh[pous]_[A-Za-z0-9]|github_pat_|BEGIN .*PRIVATE|ssh-ed25519 [A-Za-z0-9+/]{20}" "$D/$S"'
ok "run lines pass no argument (key path comes from the app user)" '! grep -E "^/opt.* /" "$D/$S"'
ok "no host or IP in the file" '! grep -qE "[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+|DEADMAN_HOST=|DEADMAN_VPS_REPO=" "$D/$S"'
o=$(EDIT='sed -i "s/ [0-9a-f]\{64\}$/ 0000000000000000000000000000000000000000000000000000000000000000/" $S' plan badsha); rc=$?
ok "plan fails with a wrong pinned sha (rc $rc)" '[ $rc != 0 ]'
[ "$fails" = 0 ] && echo "PASS" || echo "FAIL: $fails"
exit $((fails > 0))
