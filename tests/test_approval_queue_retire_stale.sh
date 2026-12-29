#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# #3681: retire_steps in tools/approval-queue closes an open retire PR whose
# steps file changed on main after the PR was cut (one comment naming the
# card) and opens a new PR for the other cards. Fake gh, temp origin.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${Q:-$D/tools/approval-queue}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
C1=9001; C2=9002
HEAD1=retire-steps-9001-9002-20261227000000
cat > "$T/gh" <<'SH'
#!/bin/sh
echo "gh $*" >> "$T/calls"
case "$1 $2" in
"pr list") [ "$LISTFAIL" = 1 ] && exit 1; cat "$T/prs" ;;
"pr close") echo '[]' > "$T/prs" ;;
"pr create") echo '[{"number":71,"headRefName":"'"$4"'"}]' > "$T/prs" ;;
api*) echo '[]' ;;
esac
SH
chmod +x "$T/gh"
export T APPROVAL_QUEUE_TEST=1 REF=origin/main GH=$T/gh REPO=OWNER/NAME LISTFAIL=0
pass() {  # one retire_steps([9001]) pass in the repo
  err=$(REPO_DIR=$R python3 -I - "$Q" 2>&1 >/dev/null <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("aq", sys.argv[1])
s = importlib.util.spec_from_loader("aq", l); m = importlib.util.module_from_spec(s)
l.exec_module(m); m.retire_steps([9001])
PY
)
  calls=$(cat "$T/calls" 2>/dev/null)
  brs=$(git -C "$T/o.git" branch --list "retire-steps-*" | tr -d " *")
}
setup() {  # $1 = 1: change 9002.steps on main after the PR branch was cut
  R=$T/repo; rm -rf "$R" "$T/o.git" "$T/calls"; mkdir -p "$R/wiki/queue"
  echo a > "$R/wiki/queue/$C1.steps"; echo b > "$R/wiki/queue/$C2.steps"
  git init -q --bare "$T/o.git"
  git -C "$R" init -q -b main
  git -C "$R" remote add origin "$T/o.git"
  git -C "$R" add -A; git -C "$R" commit -qm base
  git -C "$R" push -q origin HEAD:main
  git -C "$R" checkout -q -b "$HEAD1"
  git -C "$R" rm -q wiki/queue/$C1.steps wiki/queue/$C2.steps
  git -C "$R" commit -qm retire
  git -C "$R" push -q origin "$HEAD1"
  git -C "$R" checkout -q main
  if [ "$1" = 1 ]; then
    echo changed > "$R/wiki/queue/$C2.steps"
    git -C "$R" commit -qam change; git -C "$R" push -q origin HEAD:main
  fi
  git -C "$R" fetch -q
  echo '[{"number":70,"headRefName":"'$HEAD1'"}]' > "$T/prs"
}
setup 1; pass
ok "stale: one close" '[ "$(grep -c "pr close" <<<"$calls")" = 1 ]'
ok "stale: comment names #9002" 'grep "pr close 70" <<<"$calls" | grep -q "#9002"'
ok "stale: one new PR" '[ "$(grep -c "pr create" <<<"$calls")" = 1 ]'
new=$(grep -v "^$HEAD1\$" <<<"$brs" | head -1)
ok "stale: new branch deletes only 9001" '[ "$(git -C "$R" fetch -q origin "$new" && git -C "$R" diff --name-status FETCH_HEAD~1 FETCH_HEAD)" = "D	wiki/queue/$C1.steps" ]'
LISTFAIL=0 pass
ok "second pass: no second close" '[ "$(grep -c "pr close" <<<"$calls")" = 1 ]'
ok "second pass: no third PR" '[ "$(grep -c "pr create" <<<"$calls")" = 1 ]'
setup 0; pass
ok "unchanged: no close" '! grep -q "pr close" <<<"$calls"'
ok "unchanged: no PR" '! grep -q "pr create" <<<"$calls"'
setup 1; LISTFAIL=1 pass; LISTFAIL=0
ok "gh fails: no close" '! grep -q "pr close" <<<"$calls"'
ok "gh fails: no PR" '! grep -q "pr create" <<<"$calls"'
# #4076: a queue-ask pass with no card still closes a stale retire PR
printf '#!/bin/sh\nexit 0\n' > "$T/board"; chmod +x "$T/board"
ask() {  # one queue_ask pass, empty board
  out=$(BOARD_CMD=$T/board REPO_DIR=$R python3 -I - "$Q" 2>&1 <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("aq", sys.argv[1])
s = importlib.util.spec_from_loader("aq", l); m = importlib.util.module_from_spec(s)
l.exec_module(m); m.queue_ask("")
PY
)
  calls=$(cat "$T/calls" 2>/dev/null)
}
setup 1; ask
ok "ask no card: one close" '[ "$(grep -c "pr close" <<<"$calls")" = 1 ]'
ok "ask no card: one new PR" '[ "$(grep -c "pr create" <<<"$calls")" = 1 ]'
ask
ok "ask 2nd pass: no second close" '[ "$(grep -c "pr close" <<<"$calls")" = 1 ]'
setup 1; LISTFAIL=1 ask; LISTFAIL=0
ok "ask gh fails: one line, no close" '! grep -q "pr close" <<<"$calls" && grep -q "gh pr list failed" <<<"$out"'
if [ $fails = 0 ]; then echo "PASS: test_approval_queue_retire_stale"; else echo "FAILED: $fails"; exit 1; fi
