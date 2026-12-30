#!/bin/bash
# Card #4359 (#4298): the manager hook denies a speaker switch.
# shellcheck disable=SC2016
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
H=$(cd "$(dirname "$0")/.." && pwd)/modules/claude/continuous-work/deny-pipeline-actions.py
S=$(mktemp -d)
trap 'rm -rf "$S"' EXIT
export STATE_DIR=$S BREAK_GLASS_FILE=$S/none
fail=0
t() { # want command
  got=0
  python3 -c 'import json,sys;print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.argv[1]}}))' "$2" \
    | python3 -I "$H" 2>/dev/null || got=$?
  if [ "$got" = "$1" ]; then echo "ok   $2"
  else echo "FAIL want $1 got $got: $2"; fail=1; fi
}
t 2 "SECRETARY_SPEAKER=router tools/secretary say '#9' -F f"
t 2 "env SECRETARY_SPEAKER=router tools/secretary say '#9' -F f"
t 2 'export SECRETARY_SPEAKER=x'
t 2 "tools/secretary say --as router '#9' -F f"
t 2 "tools/secretary done --as=service '#9'"
t 0 "tools/secretary say '#9' -F f"
t 0 'tools/board verify 9'
t 0 'echo "SECRETARY_SPEAKER=router"'
echo "fail=$fail"
exit $fail
