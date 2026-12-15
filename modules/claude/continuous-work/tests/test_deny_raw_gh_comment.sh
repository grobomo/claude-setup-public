#!/bin/bash
# Tests deny-raw-gh-comment.py (#605): raw gh comment forms are denied;
# reads, secretary say and quoted text are allowed; bad input fails open.
# shellcheck disable=SC2016
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
H=$D/deny-raw-gh-comment.py
fail=0
bash_() { # want command
  got=0
  python3 -c 'import json,sys;print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.argv[1]}}))' "$2" \
    | python3 -I "$H" 2>/dev/null || got=$?
  if [ "$got" = "$1" ]; then echo "ok   $2"
  else echo "FAIL want $1 got $got: $2"; fail=1; fi
}
bash_ 2 'gh issue comment 5 --repo o/r --body hi'
bash_ 2 'gh pr comment 7 -F /tmp/x'
bash_ 2 'cd r && gh pr comment 7 -b x'
bash_ 2 'echo hi | gh issue comment 5 -F -'
bash_ 2 'x=$(gh pr comment 7 -b y)'
bash_ 2 'x=`gh pr comment 7 -b y`'
bash_ 2 'GH_TOKEN=a /usr/bin/gh pr comment 7 -b y'
bash_ 2 'gh api repos/o/r/issues/5/comments -f body=hi'
bash_ 2 'gh api -X POST repos/o/r/issues/5/comments --input f.json'
bash_ 2 'gh api repos/o/r/pulls/5/comments --method POST -F body=@f'
bash_ 0 'gh pr view 5 --comments'
bash_ 0 'gh issue view 5'
bash_ 0 'gh api repos/o/r/issues/5/comments'
bash_ 0 'gh api repos/o/r/issues/5/comments --jq ".[].body"'
bash_ 0 'gh pr list'
bash_ 0 'gh api repos/o/r/issues/5/labels -f labels[]=x'
bash_ 0 'gh api -X POST repos/o/r/pulls --input f.json'
bash_ 0 "tools/secretary say '#5' -F /tmp/x"
bash_ 0 'tools/secretary say "#5" "do not gh pr comment"'
bash_ 0 'echo "gh issue comment 5"'
bash_ 0 "grep 'gh pr comment' wiki/x.md"
bash_ 0 'git commit -F - <<EOF
gh pr comment is denied
EOF'
got=0; echo 'not json' | python3 -I "$H" 2>/dev/null || got=$?
if [ "$got" = 0 ]; then echo "ok   bad input"
else echo "FAIL bad input got $got"; fail=1; fi
echo "fail=$fail"
exit $fail
