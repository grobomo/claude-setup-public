#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# wiki/queue/2148.steps (#2148): tools/approval-queue builds the plan
# from it; the steps pass the plan. Runs on a throwaway
# repo holding the steps file and the allowlist from this checkout.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
S=wiki/queue/2148.steps
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
R=$T/repo; mkdir -p "$R"
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
for f in $S wiki/queue/allowlist.txt wiki/queue/allowlist.d/2148.txt $(awk '$1=="gsu-file"{print $2}' "$D/$S"); do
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
out=$("$D/tools/approval-queue" plan 2148 2>&1); rc=$?
ok "plan builds (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$out" | tail -5
ok "the timer list is pinned" 'printf "%s\n" "$out" | grep -q "retire-timers.txt"'
ok "the dry-run step is planned" 'printf "%s\n" "$out" | grep -q "retire-old-system.sh --dry-run claude"'
# the pinned files alone must run the two gate tools (they run from /opt)
G=$T/gsu; mkdir -p "$G/st"
while read -r f; do
  mkdir -p "$G/$(dirname "$f")"; cp -p "$D/$f" "$G/$f"
done < <(awk '$1=="gsu-file"{print $2}' "$D/$S")
: >"$G/events.jsonl"
out=$(CUTOVER_STATE=$G/st "$G/tools/cutover" get board 2>&1); rc=$?
ok "pinned files: cutover get board runs (rc $rc)" '[ $rc = 0 ] && ! printf "%s" "$out" | grep -q "Traceback\|Error"'
out=$(CUTOVER_STATE=$G/st PHASE5_EVENTS=$G/events.jsonl "$G/tools/phase5-measure" --clean builds 2>&1); rc=$?
ok "pinned files: phase5-measure --clean builds runs, no import error (rc $rc)" '[ $rc -le 1 ] && ! printf "%s" "$out" | grep -q "Traceback\|Error"'
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
