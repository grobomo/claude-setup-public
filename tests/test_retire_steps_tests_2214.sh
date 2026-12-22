#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# #2214: retire_steps in tools/approval-queue also removes the test
# that reads the steps file and the tools/local-tests.d lines that map
# the file or run that test (a .conf left empty goes), so the retire PR
# passes run-local-tests. Fake repo and origin; fake gh.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${Q:-$D/tools/approval-queue}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
R=$T/repo; mkdir -p "$R/wiki/queue" "$R/tests" "$R/tools/local-tests.d"
g() { git -C "$R" "$@"; }
echo '# s' > "$R/wiki/queue/7.steps"; echo '# s' > "$R/wiki/queue/8.steps"
printf '#!/bin/bash\ntest -f wiki/queue/7.steps\n' > "$R/tests/test_queue_7_steps.sh"
printf '#!/bin/bash\ntest -f wiki/queue/8.steps\n' > "$R/tests/test_queue_8_steps.sh"
printf '#!/bin/bash\nexit 0\n' > "$R/tests/test_keep.sh"
# a.conf: only card 7 lines (goes); b.conf: card 7 and a keeper (stays);
# c.conf: card 8 only (stays, card 8 is not retired)
printf '# steps for 7\nwiki/queue/7.steps\tbash tests/test_queue_7_steps.sh\ntests/test_queue_7_steps.sh\tbash tests/test_queue_7_steps.sh\n' > "$R/tools/local-tests.d/a.conf"
printf 'tests/test_keep.sh\tbash tests/test_keep.sh\nwiki/queue/7.steps\tbash tests/test_queue_7_steps.sh\nwiki/queue/allowlist.txt\tbash tests/test_queue_7_steps.sh\n' > "$R/tools/local-tests.d/b.conf"
printf 'wiki/queue/8.steps\tbash tests/test_queue_8_steps.sh\n' > "$R/tools/local-tests.d/c.conf"
git init -q --bare "$T/o.git"
g init -q -b main && g remote add origin "$T/o.git"
g add -A && g commit -qm base && g push -q origin HEAD:main && g fetch -q
printf '#!/bin/sh\necho "gh $*" >> %s/calls\n[ "$1 $2" = "pr list" ] && echo "[]"\nexit 0\n' "$T" > "$T/gh"; chmod +x "$T/gh"
export APPROVAL_QUEUE_TEST=1 REPO_DIR=$R REF=origin/main GH=$T/gh REPO=OWNER/NAME
python3 -I - "$Q" <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("aq", sys.argv[1])
s = importlib.util.spec_from_loader("aq", l); m = importlib.util.module_from_spec(s)
l.exec_module(m); m.retire_steps([7])
PY
B=$(git -C "$T/o.git" branch --list "retire-steps-7-*" | tr -d " *" | head -1)
ok "a retire branch was pushed" '[ -n "$B" ]'
git clone -q -b "$B" "$T/o.git" "$T/res"
ok "7.steps removed" '[ ! -e "$T/res/wiki/queue/7.steps" ]'
ok "test for 7 removed" '[ ! -e "$T/res/tests/test_queue_7_steps.sh" ]'
ok "conf with only card 7 lines removed" '[ ! -e "$T/res/tools/local-tests.d/a.conf" ]'
ok "keeper line stays, card 7 lines gone" 'grep -q test_keep "$T/res/tools/local-tests.d/b.conf" && ! grep -q "queue.7" "$T/res/tools/local-tests.d/b.conf"'
ok "card 8 untouched" '[ -e "$T/res/wiki/queue/8.steps" ] && [ -e "$T/res/tests/test_queue_8_steps.sh" ] && [ -e "$T/res/tools/local-tests.d/c.conf" ]'
ok "nothing else names card 7 tests" '! grep -rq "test_queue_7_steps" "$T/res/tools"'
# run-local-tests on the result: every selected command exists and passes
cmds=$(cd "$T/res" && LOCAL_TESTS_CONF="$T/res/tools/local-tests.d" python3 -I "$D/tools/run-local-tests" --list tests/test_keep.sh wiki/queue/allowlist.txt wiki/queue/8.steps)
ok "run-local-tests selects only existing tests" '[ -n "$cmds" ] && for c in $(printf "%s\n" "$cmds" | sed "s/^bash //"); do [ -f "$T/res/$c" ] || exit 1; done'
ok "the selected tests pass on the result" '(cd "$T/res" && printf "%s\n" "$cmds" | while read -r c; do $c >/dev/null || exit 1; done)'
if [ $fails = 0 ]; then echo "PASS: test_retire_steps_tests_2214"; else echo "FAILED: $fails"; exit 1; fi
