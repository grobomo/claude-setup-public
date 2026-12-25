#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# #2963: retire_steps opens no PR while another test (not the one it
# drops) still reads wiki/queue/N.steps, and names that file:line
# (PR 2532 broke the probe test). Fake repo, origin and gh.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${Q:-$D/tools/approval-queue}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
R=$T/repo; mkdir -p "$R/wiki/queue" "$R/tests/runner" "$R/tools/local-tests.d"
g() { git -C "$R" "$@"; }
for n in 7 8 17; do echo '# s' > "$R/wiki/queue/$n.steps"; done
# card 7: a probe test reads it, and a conf line runs a check on it
printf '#!/bin/bash\ntest -f wiki/queue/7.steps\n' > "$R/tests/runner/test_probe.sh"
printf 'x.sh\tpython3 tools/pins wiki/queue/7.steps\n' > "$R/tools/local-tests.d/p.conf"
# card 8: only its own test and conf line (dropped): clean.
# 17.steps is a near name, never a hit for 7
printf '#!/bin/bash\ntest -f wiki/queue/8.steps\n' > "$R/tests/test_queue_8_steps.sh"
printf 'wiki/queue/8.steps\tbash tests/test_queue_8_steps.sh\nkeep\tbash tests/k.sh\n' > "$R/tools/local-tests.d/q.conf"
printf 'test -f wiki/queue/17.steps\n' > "$R/tests/test_near.sh"
git init -q --bare "$T/o.git"
g init -q -b main && g remote add origin "$T/o.git"
g add -A && g commit -qm base && g push -q origin HEAD:main && g fetch -q
printf '#!/bin/sh\necho "gh $*" >> %s/calls\n[ "$1 $2" = "pr list" ] && echo "[]"\nexit 0\n' "$T" > "$T/gh"; chmod +x "$T/gh"
export APPROVAL_QUEUE_TEST=1 REPO_DIR=$R REF=origin/main GH=$T/gh REPO=OWNER/NAME
retire() {
python3 -I - "$Q" "$@" <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("aq", sys.argv[1])
s = importlib.util.spec_from_loader("aq", l); m = importlib.util.module_from_spec(s)
l.exec_module(m); m.retire_steps([int(a) for a in sys.argv[2:]])
PY
}
: > "$T/calls"; err=$(retire 7 2>&1)
ok "7: no PR, no branch" '! grep -q "pr create" "$T/calls" && [ -z "$(git -C "$T/o.git" branch --list "retire-steps-7-*")" ]'
ok "7: names the probe test line" 'echo "$err" | grep -q "still read, no retire PR: tests/runner/test_probe.sh:2"'
ok "7: names the conf line" 'echo "$err" | grep -q "tools/local-tests.d/p.conf:1"'
ok "7: the clone is untouched" '[ -f "$R/wiki/queue/7.steps" ] && [ -z "$(g status --porcelain)" ]'
: > "$T/calls"; err=$(retire 7 8 2>&1)
ok "7+8: one stray card blocks the batch" '! grep -q "pr create" "$T/calls"'
: > "$T/calls"; err=$(retire 8 2>&1)
ok "8: own test only -> PR opened" 'grep -q "pr create --head retire-steps-8-" "$T/calls"'
ok "8: near name 17.steps is no hit" '! echo "$err" | grep -q "still read"'
if [ $fails = 0 ]; then echo "PASS: test_approval_queue_retire_refs"; else echo "FAILED: $fails"; exit 1; fi
