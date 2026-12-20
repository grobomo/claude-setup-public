#!/bin/bash
# Tests guard-manager-ok.py (#1659): a "Manager: OK on SHA" review over
# a "changes" auto-review of the same head is denied; ok file, no file,
# override phrase, other SHA and heredoc data are allowed. Temp state.
# shellcheck disable=SC2016,SC2015
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
H=${1:-$D/guard-manager-ok.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/state; unset REVIEW_DIR
R=$STATE_DIR/auto-reviews; mkdir -p "$R"
S=6971ec9663db0123456789abcdef0123456789ab
printf '[auto-review] changes\nFixes: stat fail\n' \
  > "$R/pr-1295-${S:0:12}-1.md"
printf '[auto-review] ok\n' > "$R/pr-7-${S:0:12}-1.md"
fail=0
run() {
  python3 -c 'import json,sys;print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.argv[1]},"cwd":sys.argv[2]}))' "$1" "$T" \
    | python3 -I "$H" 2>"$T/err"; echo $?
}
t() { # want command
  got=$(run "$2")
  if [ "$got" = "$1" ]; then echo "ok   $2" | head -1
  else echo "FAIL want $1 got $got: $2"; fail=1; fi
}
t 2 "gh pr review 1295 --approve -b \"Manager: OK on $S\""
grep -q 'Fixes: stat fail' "$T/err" && grep -q "pr-1295-" "$T/err" \
  && echo "ok   deny shows path and Fixes" \
  || { echo "FAIL deny text"; cat "$T/err"; fail=1; }
t 2 "gh pr review 1295 -c -F - <<'EOF'
Manager: OK on ${S:0:12}
EOF"
# #1665: a PR number after a no-value flag is still the PR
t 2 "gh pr review --approve 1295 -b \"Manager: OK on $S\""
t 2 "gh pr review -c 1295 -b \"Manager: OK on $S\""
t 2 "gh pr review --request-changes #1295 -b \"Manager: OK on $S\""
t 0 "gh pr review --approve 7 -b \"Manager: OK on $S\""
printf 'Manager: OK on %s\n' "$S" > "$T/body.md"
t 2 "gh pr review 1295 --approve -F body.md"
t 0 "gh pr review 7 --approve -b \"Manager: OK on $S\""
t 0 "gh pr review 8 --approve -b \"Manager: OK on $S\""
t 0 "gh pr review 1295 -b \"Manager: OK on $S overrides auto-review: stat is a false fail\""
t 0 "gh pr review 1295 -b \"Manager: OK on 1111111111112222\""
t 0 "cat > note.md <<'EOF'
gh pr review 1295 -b \"Manager: OK on $S\"
EOF"
got=$(echo 'not json' | python3 -I "$H" 2>/dev/null; echo $?)
[ "$got" = 0 ] && echo "ok   bad input" || { echo "FAIL bad input"; fail=1; }
grep -q 'guard-manager-ok.py' "$D/install-continuous-work.sh" \
  && echo "ok   registered" || { echo "FAIL not registered"; fail=1; }
[ "$fail" = 0 ] && echo PASS || echo FAIL
exit "$fail"
