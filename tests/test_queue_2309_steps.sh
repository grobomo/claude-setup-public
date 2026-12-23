#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# wiki/queue/2309.steps (#2309, #2331): tools/approval-queue builds the plan
# from it; the steps pass the plan. Runs on a throwaway
# repo holding the steps file and the allowlist from this checkout.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
S=wiki/queue/2309.steps
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
R=$T/repo; mkdir -p "$R"
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
for f in $S wiki/queue/allowlist.txt wiki/queue/allowlist.d/2309.txt $(awk '$1=="gsu-file"{print $2}' "$D/$S"); do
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
out=$("$D/tools/approval-queue" plan 2309 2>&1); rc=$?
ok "plan builds (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$out" | tail -5
ok "the installer run is planned" 'printf "%s\n" "$out" | grep -q "install-pain-inputs-dirs.sh claude"'
# the pin must match the script blob at HEAD
want=$(awk '$1=="gsu-file"{print $4}' "$D/$S")
cur=$(sha256sum < "$D/modules/pain/install-pain-inputs-dirs.sh" | cut -d" " -f1)
ok "pinned sha256 matches the script" '[ "$want" = "$cur" ]'
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
