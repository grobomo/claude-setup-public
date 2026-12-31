#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4380: the manager hand-work guard denies hand work, allows delegating.
# shellcheck disable=SC2016
set -u
H=${HOOK:-$(cd "$(dirname "$0")/.." && pwd)/modules/claude/manager-hand-work-guard/deny-manager-hand-work.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf 'x\n<!-- manager: changes -->\n' > "$T/marker.md"
printf 'fine\n' > "$T/plain.md"
fail=0
run() { # want tool json
  got=0
  python3 -I "$H" <<<"$2" >/dev/null 2>"$T/err" || got=$?
  if [ "$got" = "$1" ]; then echo "ok   $2"
  else echo "FAIL want $1 got $got: $2"; fail=1; fi
}
b() { run "$1" "$(python3 -c 'import json,sys;print(json.dumps({"tool_name":"Bash","cwd":sys.argv[2],"tool_input":{"command":sys.argv[1]}}))' "$2" "${3:-/home/x/repo}")"; }
f() { run "$1" "$(python3 -c 'import json,sys;print(json.dumps({"tool_name":sys.argv[2],"tool_input":{"file_path":sys.argv[3]}}))' x "$2" "$3")"; }
b 2 'git fetch origin pull/12/head:pr12'
b 2 'git fetch origin refs/qa/pr12'
b 2 'git worktree add .wt1 main'
b 2 'tools/run-local-tests'
b 2 'nice tools/run-mutation f a b -- true'
b 2 'tools/approve-pr 5 ok'
b 2 'cd x && bash tools/run-local-tests'
b 2 'git commit -m x'
b 2 'git push origin main'
b 2 'git -C /home/x/repo commit -m x' "$T"
b 2 "tools/secretary say '#5' -F $T/marker.md"
b 2 "tools/secretary say '#5' -f x --body ' manager: changes '"
b 0 'git fetch origin main'
b 0 'git status'
b 0 'git log -3'
b 0 'git commit -m x' "$T"
b 0 "tools/secretary say '#5' -F $T/plain.md"
b 0 'tools/delegate "run-local-tests is red"'
b 0 'tools/board list'
b 0 'tools/answer-flag 5 yes'
b 0 'echo "tools/run-local-tests"'
b 0 'cat wiki/README.md'
f 2 Edit /home/x/repo/tools/board
f 2 Write /home/x/repo/wiki/x.md
f 0 Write "$T/draft.md"
f 0 Write "$HOME/.claude/projects/p/memory/m.md"
run 0 'not json'
echo "fail=$fail"
exit $fail
