#!/bin/bash
# Card #1712 (B10, #1420): the manager's PreToolUse hook denies raw gh
# comment, review and API post calls; reads and secretary say pass.
# shellcheck disable=SC2016
set -u
H=$(cd "$(dirname "$0")/.." && pwd)/modules/claude/continuous-work/deny-raw-gh-comment.py
fail=0
t() { # want command
  got=0
  python3 -c 'import json,sys;print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.argv[1]}}))' "$2" \
    | python3 -I "$H" 2>/dev/null || got=$?
  if [ "$got" = "$1" ]; then echo "ok   $2"
  else echo "FAIL want $1 got $got: $2"; fail=1; fi
}
t 2 'gh issue comment 5 --body hi'
t 2 'gh pr comment 7 --body hi'
t 2 'gh pr review 7 --approve'
t 2 'gh pr review 7 -c -b hi'
t 2 'gh api -X POST repos/o/r/issues/5/comments -f body=hi'
t 0 'gh issue view 5'
t 0 'gh pr list'
t 0 'gh pr view 7'
t 0 "tools/secretary say '#5' -F /tmp/x"
echo "fail=$fail"
exit $fail
