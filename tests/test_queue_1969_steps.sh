#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# wiki/queue/1969.steps (#1969): tools/approval-queue builds the plan
# from it, so every gsu-file hash matches the file in this tree and
# every step is on the allowlist. Runs on a throwaway repo holding the
# steps file, the allowlist and the pinned files from this checkout.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
S=wiki/queue/1969.steps
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
R=$T/repo; mkdir -p "$R"
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
files=$(awk '$1 == "gsu-file" { print $2 }' "$D/$S")
for f in $S wiki/queue/allowlist.txt $files; do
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
out=$("$D/tools/approval-queue" plan 1969 2>&1); rc=$?
ok "plan builds (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$out" | tail -5
n=$(printf '%s\n' "$files" | wc -l)
ok "one pin per gsu-file ($n)" '[ "$(printf "%s\n" "$out" | grep -c "^\$ gsu-file ")" = "$n" ]'
ok "installer and login check in the plan" 'printf "%s\n" "$out" | grep -q "install-phase2-units.sh claude" && printf "%s\n" "$out" | grep -q check-repair-login.sh'
ok "every pinned file is under /opt/claude-setup" '! awk "\$1==\"gsu-file\" && \$3 !~ /^\/opt\/claude-setup\//" "$D/$S" | grep -q .'
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
