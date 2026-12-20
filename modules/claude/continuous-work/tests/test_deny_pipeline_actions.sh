#!/bin/bash
# Tests deny-pipeline-actions.py (#1597): the manager's pipeline actions
# are denied; with a valid break-glass flag they run and are logged; an
# expired, reasonless or too-long flag blocks again. Quoted text and
# other commands are allowed. State lives in a temp dir (never real).
# shellcheck disable=SC2016
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
H=${1:-$D/deny-pipeline-actions.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/state
unset BREAK_GLASS_FILE
FLAG=$STATE_DIR/break-glass-pipeline; LOG=$STATE_DIR/break-glass.log
mkdir -p "$STATE_DIR"
fail=0
run() { # command -> exit code
  python3 -c 'import json,sys;print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.argv[1]}}))' "$1" \
    | python3 -I "$H" 2>/dev/null; echo $?
}
bash_() { # want command
  got=$(run "$2")
  if [ "$got" = "$1" ]; then echo "ok   $2"
  else echo "FAIL want $1 got $got: $2"; fail=1; fi
}
now=$(date +%s)
flag() { printf 'reason: %s\nexpires: %s\n' "$1" "$2" > "$FLAG"; }

echo "== no flag: every pipeline action denied"
bash_ 2 'tools/hand-merge-pr 12'
bash_ 2 'cd r && tools/hand-merge-pr 12 --over-changes "x"'
bash_ 2 'python3 tools/hand-merge-pr 12'
bash_ 2 'tools/approve-pr 12'
bash_ 2 'gh pr merge 12 --squash'
bash_ 2 'gh -R o/r pr merge 12'
bash_ 2 '/usr/bin/gh pr merge 12'
bash_ 2 'x=$(gh pr merge 12)'
bash_ 2 'tools/board add Now "t" "b" --label worker-ok'
bash_ 2 'tools/board add Next t --label "worker-ok"'
bash_ 2 'tools/board add Next t --label=worker-ok'
bash_ 2 'echo hi && gh pr merge 3'
echo "== allowed"
bash_ 0 'tools/board add Next "t" "b"'
bash_ 0 'tools/board add Next t --label manager'
bash_ 0 'tools/board list'
bash_ 0 'gh pr view 12'
bash_ 0 'gh pr list'
bash_ 0 'echo "gh pr merge 12"'
bash_ 0 "grep 'hand-merge-pr' wiki/x.md"
bash_ 0 'git commit -F - <<EOF
tools/approve-pr is denied
EOF'
bash_ 0 'cat tools/hand-merge-pr'
got=$(echo 'not json' | python3 -I "$H" 2>/dev/null; echo $?)
if [ "$got" = 0 ]; then echo "ok   bad input"; else echo "FAIL bad input got $got"; fail=1; fi
[ ! -e "$LOG" ] && echo "ok   no log line without a flag" || { echo "FAIL log written"; fail=1; }

echo "== valid flag: runs, logged"
flag "fixture reason" $((now + 600))
bash_ 0 'gh pr merge 12 --squash'
bash_ 0 'tools/approve-pr 13'
if [ "$(wc -l < "$LOG")" = 2 ] && grep -q "reason: fixture reason" "$LOG" \
   && grep -q "gh pr merge" "$LOG" && grep -q "tools/approve-pr 13" "$LOG"; then
  echo "ok   2 log lines with reason and command"; else echo "FAIL log: $(cat "$LOG" 2>/dev/null)"; fail=1; fi
bash_ 0 'gh pr view 1'
[ "$(wc -l < "$LOG")" = 2 ] && echo "ok   allowed command is not logged" || { echo "FAIL extra log line"; fail=1; }
iso=$(date -u -d "@$((now + 600))" +%Y-%m-%dT%H:%M:%SZ)
flag "iso expiry" "$iso"
bash_ 0 'tools/hand-merge-pr 5'

echo "== expired / bad flags block again"
before=$(wc -l < "$LOG")
flag "old" $((now - 5));                      bash_ 2 'tools/hand-merge-pr 5'
flag "old iso" "2020-01-01T00:00:00Z";        bash_ 2 'gh pr merge 5'
flag "" $((now + 600));                       bash_ 2 'gh pr merge 5'
flag "too long" $((now + 5 * 3600));          bash_ 2 'gh pr merge 5'
flag "no zone" "2099-01-01T00:00:00";         bash_ 2 'gh pr merge 5'
flag "junk" "tomorrow";                       bash_ 2 'gh pr merge 5'
printf 'expires: %s\n' $((now + 600)) > "$FLAG"; bash_ 2 'gh pr merge 5'
rm -f "$FLAG";                                bash_ 2 'gh pr merge 5'
[ "$(wc -l < "$LOG")" = "$before" ] && echo "ok   denied uses write no log line" || { echo "FAIL log grew"; fail=1; }

echo "== log not writable: denied"
flag "ok flag" $((now + 600))
rm -f "$LOG"; mkdir "$LOG"
bash_ 2 'gh pr merge 5'
echo "fail=$fail"
exit $fail
