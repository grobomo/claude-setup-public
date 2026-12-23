#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# wiki/queue/2356.steps (#2356, #2331): tools/approval-queue builds the plan
# from it; the steps pass the plan. Runs on a throwaway
# repo holding the steps file and the allowlist from this checkout.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
S=wiki/queue/2356.steps
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
R=$T/repo; mkdir -p "$R"
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
for f in $S wiki/queue/allowlist.txt wiki/queue/allowlist.d/2356.txt $(awk '$1=="gsu-file"{print $2}' "$D/$S"); do
  mkdir -p "$R/$(dirname "$f")"; cp -p "$D/$f" "$R/$f"
done
g() { git -C "$R" "$@"; }
git init -q --bare "$T/o.git"
g init -q -b main && g remote add origin "$T/o.git"
g add -A && g commit -qm base && g push -q origin HEAD:main && g fetch -q
for x in board sec gh; do printf '#!/bin/sh\n' > "$T/$x"; chmod +x "$T/$x"; done
export APPROVAL_QUEUE_TEST=1 PLANS_DIR=$T/plans STATE_DIR=$T/state
export REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board
export SECRETARY_CMD=$T/sec GH=$T/gh REPO=OWNER/NAME
out=$("$D/tools/approval-queue" plan 2356 2>&1); rc=$?
ok "plan builds (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$out" | tail -5
ok "du is planned" 'printf "%s\n" "$out" | grep -q "du -xm -d1 /var/tmp"'
ok "measure is planned" 'printf "%s\n" "$out" | grep -q "claude-measure-disk claude"'
# read-only: every step is the measure or du -xm -d1 DIR
bad=$(grep -v '^#' "$D/$S" | grep -v -E '^(/usr/local/sbin/claude-measure-disk claude|/usr/bin/du -xm -d1 /(home/claude[234]|var/lib|var/log/sudo-io|var/log/audit|var/tmp))$')
ok "every step only reads" '[ -z "$bad" ]'
ok "7 du lines" '[ "$(grep -c "^/usr/bin/du " "$D/$S")" = 7 ]'
al=$(grep -v -e '^#' -e '^$' "$D/wiki/queue/allowlist.d/2356.txt")
ok "allowlist.d allows only du" '[ "$al" = /usr/bin/du ]'
ok "header says Undo: nothing, read-only" 'grep -q "Undo: nothing, read-only" "$D/$S"'
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
