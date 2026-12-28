#!/bin/bash
# Tests guard-protected-merge.py (#578) with a fake gh on PATH and
# the real checker + CODEOWNERS (copied into a temp tree).
# PR 1: protected, no OK. PR 2: protected, OK on head -> allow.
# PR 3: protected, OK on an older commit. PR 4: clean.
# PR 5: gh fails -> deny (fail closed). PR 6: rename away from a
# protected path. PR 7: OK, then a send-back comment -> deny (#709).
# PR 2: send-back, then OK -> allow. PR 8: OK, no comments -> allow.
# PR 9: comments read fails -> deny. PR 10: OK, send-back, new OK
# -> deny too (#716): an OK'd protected PR goes through
# tools/hand-merge-pr; only a clean PR (4) is allowed raw.
# Test commands are literal strings.
# shellcheck disable=SC2016
set -u
D=$(cd "$(dirname "$0")/../../../.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
M=$T/modules/claude/continuous-work
mkdir -p "$M" "$T/tools" "$T/.github" "$T/bin"
cp "$D/modules/claude/continuous-work/guard-protected-merge.py" \
   "$D/modules/claude/continuous-work/block-sudo-probes.py" "$M/"
cp "$D/tools/check-protected-paths" "$T/tools/"
cp "$D/.github/CODEOWNERS" "$T/.github/"
cat >"$T/bin/gh" <<'GH'
#!/bin/bash
H=1111111111111111111111111111111111111111
OLD=2222222222222222222222222222222222222222
P=tools/check-protected-paths
T0=2026-12-16T04:10:00Z T1=2026-12-16T04:14:40Z
T2=2026-12-16T04:18:58Z C='<!-- manager: changes -->'
T3=2026-12-16T04:20:00Z
echo "$*" >>"${0%/*}/argv.log"
if [ "$1 $2" = "pr view" ]; then
  n=${3##*/}
  [ "$n" = 5 ] && { echo "boom" >&2; exit 1; }
  echo "{\"number\":$n,\"headRefOid\":\"$H\","\
"\"url\":\"https://github.com/o/r/pull/$n\"}"
  exit 0
fi
case "${4%%\?*}" in
  repos/o/r/pulls/4/files) echo '[[{"filename":"wiki/x.md"}]]' ;;
  repos/o/r/pulls/6/files)
    echo "[[{\"filename\":\"t/x\",\"previous_filename\":\"$P\"}]]" ;;
  */files) echo "[[{\"filename\":\"$P\"}]]" ;;
  repos/o/r/pulls/2/reviews) echo "[[{\"commit_id\":\"$OLD\","\
"\"body\":\"no\"},{\"commit_id\":\"$H\",\"user\":{\"login\":\"Boss\"},\"body\":\"Manager: OK x\","\
"\"submitted_at\":\"$T1\"}]]" ;;
  repos/o/r/pulls/[789]/reviews) echo "[[{\"commit_id\":\"$H\","\
"\"user\":{\"login\":\"Boss\"},\"body\":\"Manager: OK\",\"submitted_at\":\"$T1\"}]]" ;;
  repos/o/r/pulls/11/reviews) echo "[[{\"commit_id\":\"$H\","\
"\"user\":{\"login\":\"worker\"},\"body\":\"Manager: OK\","\
"\"submitted_at\":\"$T1\"}]]" ;;
  repos/o/r/pulls/3/reviews)
    echo "[[{\"commit_id\":\"$OLD\",\"user\":{\"login\":\"Boss\"},\"body\":\"Manager: OK\"}]]" ;;
  repos/o/r/pulls/10/reviews) echo "[[{\"commit_id\":\"$H\","\
"\"user\":{\"login\":\"Boss\"},\"body\":\"Manager: OK\",\"submitted_at\":\"$T3\"},"\
"{\"commit_id\":\"$H\",\"user\":{\"login\":\"Boss\"},\"body\":\"Manager: OK\","\
"\"submitted_at\":\"$T1\"}]]" ;;
  */reviews) echo '[[]]' ;;
  repos/o/r/issues/2/comments)
    echo "[[{\"body\":\"$C\",\"created_at\":\"$T0\"}]]" ;;
  repos/o/r/issues/7/comments) echo "[[{\"body\":\"hi\","\
"\"created_at\":\"$T0\"}],[{\"body\":\"x\\n$C\","\
"\"created_at\":\"$T2\",\"html_url\":\"u7\"}]]" ;;
  repos/o/r/issues/10/comments)
    echo "[[{\"body\":\"$C\",\"created_at\":\"$T2\"}]]" ;;
  repos/o/r/issues/9/comments) echo nope >&2; exit 1 ;;
  */comments) echo '[[]]' ;;
  *) exit 1 ;;
esac
GH
chmod +x "$T/bin/gh"
fail=0
export MANAGER_LOGIN=boss HOME=$T/home
run() { # $1 = expected exit, $2 = command
  j=$(python3 -I -c 'import json,sys;print(json.dumps({"tool_input":{"command":sys.argv[1]}}))' "$2")
  out=$(printf '%s' "$j" | PATH="$T/bin:$PATH" python3 -I "$M/guard-protected-merge.py" 2>&1)
  rc=$?
  if [ "$rc" = "$1" ]; then echo "ok   $1 <- $2"
  else echo "FAIL want $1 got $rc <- $2 :: $out"; fail=1; fi
}
run 2 'gh pr merge 1 --squash'
run 2 'gh pr merge 2 --squash'
run 2 'gh pr merge 3 --squash'
run 0 'gh pr merge 4 --squash'
run 2 'gh pr merge 5 --squash'
run 2 'gh pr merge 6 --squash'
run 2 'gh pr merge 7 --squash'
run 2 'gh pr merge 8 --squash'
run 2 'gh pr merge 9 --squash'
run 2 'gh pr merge 10 --squash'
# #1545: same text from another login -> denied
run 2 'gh pr merge 11 --squash'
run 2 'gh pr merge --squash -R o/r 1'
run 0 'gh pr merge -R o/r --squash https://github.com/o/r/pull/4'
run 2 'git pull && gh pr merge 1 -s --body "ok"'
run 2 'gh pr merge 4 && gh pr merge 1'
run 2 'gh pr merge --squash'
run 2 'gh pr merge $N --squash'
# not a merge, or only text about one -> untouched
run 0 'git merge origin/main'
run 0 'git commit -m "hand gh pr merge of PR 1"'
run 0 'grep -n "gh pr merge" wiki/howto/self-merge-worker-prs.md'
run 0 'tools/self-merge-pr 1'
# slow gh (#602): a hook timeout fails open, so the hook must deny
# itself inside its budget. The temp copy gets BUDGET = 2 s (the real
# one is 45 s, under the hook entry's "timeout": 60).
sed -i 's/^BUDGET = .*/BUDGET = 2/' "$M/guard-protected-merge.py"
mkdir "$T/slow"
printf '#!/bin/bash\nsleep 30\n' >"$T/slow/gh"
chmod +x "$T/slow/gh"
t0=$SECONDS
out=$(printf '{"tool_input":{"command":"gh pr merge 4"}}' |
  PATH="$T/slow:$PATH" python3 -I "$M/guard-protected-merge.py" 2>&1)
rc=$?; el=$((SECONDS - t0))
if [ "$rc" = 2 ] && [ "$el" -lt 10 ]; then
  echo "ok   slow gh denied in ${el}s"
else echo "FAIL slow gh: rc $rc in ${el}s :: $out"; fail=1; fi
# the installer gives the hook an explicit timeout under 60+
if grep -q 'guard-protected-merge.py.*timeout=60' \
  "$D/modules/claude/continuous-work/install-continuous-work.sh"; then
  echo "ok   hook entry has timeout"
else echo "FAIL hook entry has no timeout"; fail=1; fi
# message names the head and the OK text
m=$(printf '%s' '{"tool_input":{"command":"gh pr merge 1"}}' \
  | PATH="$T/bin:$PATH" python3 -I "$M/guard-protected-merge.py" 2>&1)
case "$m" in *"Manager: OK"*1111111*) echo "ok   message";;
  *) echo "FAIL message: $m"; fail=1;; esac
# send-back message names the comment URL
m=$(printf '%s' '{"tool_input":{"command":"gh pr merge 7"}}' \
  | PATH="$T/bin:$PATH" python3 -I "$M/guard-protected-merge.py" 2>&1)
case "$m" in *"sent back after the OK (u7)"*) echo "ok   message 7";;
  *) echo "FAIL message 7: $m"; fail=1;; esac
# OK'd protected PR: still denied, hint names the tool (#716)
m=$(printf '%s' '{"tool_input":{"command":"gh pr merge 2"}}' \
  | PATH="$T/bin:$PATH" python3 -I "$M/guard-protected-merge.py" 2>&1)
case "$m" in *"tools/hand-merge-pr 2"*) echo "ok   hint 2";;
  *) echo "FAIL hint 2: $m"; fail=1;; esac
# #1545: another login's OK is no OK: asks for a review
m=$(printf '%s' '{"tool_input":{"command":"gh pr merge 11"}}' \
  | PATH="$T/bin:$PATH" python3 -I "$M/guard-protected-merge.py" 2>&1)
case "$m" in *"Review it, then post"*) echo "ok   worker OK ignored";;
  *) echo "FAIL worker OK: $m"; fail=1;; esac
# #1545: no manager login configured -> denied, with the reason
m=$(printf '%s' '{"tool_input":{"command":"gh pr merge 2"}}' \
  | env -u MANAGER_LOGIN PATH="$T/bin:$PATH" \
  python3 -I "$M/guard-protected-merge.py" 2>&1)
case "$m" in *"MANAGER_LOGIN is not set"*) echo "ok   no config";;
  *) echo "FAIL no config: $m"; fail=1;; esac
# login from board.env works
mkdir -p "$T/home/.config/claude-setup"
echo 'MANAGER_LOGIN=boss' >"$T/home/.config/claude-setup/board.env"
m=$(printf '%s' '{"tool_input":{"command":"gh pr merge 2"}}' \
  | env -u MANAGER_LOGIN PATH="$T/bin:$PATH" \
  python3 -I "$M/guard-protected-merge.py" 2>&1)
case "$m" in *"tools/hand-merge-pr 2"*) echo "ok   board.env";;
  *) echo "FAIL board.env: $m"; fail=1;; esac
# #3614: comments read asks 100 per page
if grep -q 'issues/7/comments?per_page=100$' "$T/bin/argv.log"
then echo "ok   comments per_page=100"
else echo "FAIL comments per_page"; fail=1; fi
echo "fail=$fail"
[ "$fail" = 0 ]
