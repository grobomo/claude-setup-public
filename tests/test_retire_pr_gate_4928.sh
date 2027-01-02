#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck disable=SC2016,SC2034  # eval strings
# #4928: (a) retiring the last login steps file keeps the login lints
# green, (b) a retire PR with an extra file or added line gets no .ok,
# (c) a red local test means no retire branch and one card.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
Q=$D/tools/approval-queue
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
# (a) a tree with no live steps file: both lints pass
A=$T/a; mkdir -p "$A/wiki/queue" "$A/tests/fixtures" "$A/modules/claude/second-claude-user"
cp "$D"/tests/test_gsu_steps_login_limit.sh "$D"/tests/test_queue_login_step_limit.sh "$A/tests/"
cp "$D"/tests/fixtures/login-step.steps "$A/tests/fixtures/"
cp "$D"/modules/claude/second-claude-user/{login-claude-with-setup-token.sh,renew-claude-logins-root.sh} "$A/modules/claude/second-claude-user/"
ok "(a) no live login step: gsu limit lint passes" 'bash "$A/tests/test_gsu_steps_login_limit.sh" >/dev/null'
ok "(a) no live login step: limit size lint passes" 'bash "$A/tests/test_queue_login_step_limit.sh" >/dev/null'
# (b) the .ok decision
Z=$(cat <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("aq", sys.argv[1])
s = importlib.util.spec_from_loader("aq", l); m = importlib.util.module_from_spec(s)
l.exec_module(m)
f = ["wiki/queue/7.steps", "tests/test_queue_7_steps.sh", "tools/local-tests.d/a.conf"]
r = lambda files, diff="-x\n", c=True, ci=True: m.retire_pr_ok_reason(1, files, diff, ["7"], c, ci)
print("clean=" + r(f))
print("extra=" + r(f + ["tools/route-start"]))
print("added=" + r(f, "-x\n+y\n"))
print("nocomment=" + r(f, c=False))
print("red=" + r(f, ci=False))
PY
)
export APPROVAL_QUEUE_TEST=1
# shellcheck disable=SC2034  # used in the eval strings
out=$(python3 -I -c "$Z" "$Q" 2>&1)
ok "(b) clean retire PR gets the .ok" 'echo "$out" | grep -qx "clean="'
ok "(b) extra file: no .ok" 'echo "$out" | grep -q "^extra=extra file"'
ok "(b) added line: no .ok" 'echo "$out" | grep -q "^added=the diff adds"'
ok "(b) missing comment: no .ok" 'echo "$out" | grep -q "^nocomment=a card"'
ok "(b) red CI: no .ok" 'echo "$out" | grep -q "^red=CI"'
# (c) a red local test: no branch, one card
R=$T/repo; mkdir -p "$R/wiki/queue" "$R/tests"
g() { git -C "$R" "$@"; }
echo '# s' > "$R/wiki/queue/7.steps"
printf '#!/bin/bash\n# reads wiki/queue\nexit 1\n' > "$R/tests/test_lint.sh"
git init -q --bare "$T/o.git"
g init -q -b main && g remote add origin "$T/o.git"
g add -A && g commit -qm base && g push -q origin HEAD:main && g fetch -q
printf '#!/bin/sh\necho "gh $*" >> %s/calls\n[ "$1 $2" = "pr list" ] && echo "[]"\nexit 0\n' "$T" > "$T/gh"
printf '#!/bin/sh\necho "board $*" >> %s/board\n' "$T" > "$T/board"; chmod +x "$T/gh" "$T/board"
export REPO_DIR=$R REF=origin/main GH=$T/gh BOARD_CMD=$T/board REPO=OWNER/NAME STATE_DIR=$T/st
for i in 1 2; do
python3 -I - "$Q" <<'PY' 2>"$T/err$i"
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("aq", sys.argv[1])
s = importlib.util.spec_from_loader("aq", l); m = importlib.util.module_from_spec(s)
l.exec_module(m); m.retire_steps([7])
PY
done
ok "(c) no retire branch pushed" '[ -z "$(git -C "$T/o.git" branch --list "retire-steps-*")" ]'
ok "(c) no gh pr create" '! grep -q "pr create" "$T/calls"'
ok "(c) failing test printed" 'grep -q "tests/test_lint.sh" "$T/err1"'
ok "(c) exactly one card after two passes" '[ "$(grep -c "^board add" "$T/board")" = 1 ]'
if [ $fails = 0 ]; then echo "PASS: test_retire_pr_gate_4928"; else echo "FAILED: $fails"; exit 1; fi
