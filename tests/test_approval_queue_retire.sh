#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# #4145: retire_steps (a) drops the hermetic allow-list line of each
# test it deletes, (b) keeps a test another tracked file names, (c)
# waits for a detached job's result to say done. Fake repo, gh.
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${Q:-$D/tools/approval-queue}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"
  else echo "FAIL: $1"; fails=$((fails+1)); fi; }
R=$T/repo; S=$T/state
mkdir -p "$R/wiki/queue" "$R/tests" "$R/tools/local-tests.d" "$S"
g() { git -C "$R" "$@"; }
for n in 5 6 7 9; do echo '# s' > "$R/wiki/queue/$n.steps"; done
for n in 5 6 7; do
  echo "cat wiki/queue/$n.steps" > "$R/tests/test_queue_${n}_steps.sh"
done
# card 7: only a wiki page names its test
echo 'see tests/test_queue_7_steps.sh' > "$R/wiki/rca.md"
printf 'tests/test_queue_5_steps.sh\ntests/a.sh\n' \
  > "$R/tests/hermetic-header-allowlist.txt"
printf 'x\tbash tests/test_queue_6_steps.sh\n' \
  > "$R/tools/local-tests.d/q.conf"
# card 6: another tool uses its test
echo 'PIN=bash tests/test_queue_6_steps.sh' > "$R/tools/repin"
# card 9: starts a detached job
P=/usr/local/lib/x/start-maintenance-detached.sh
echo "$P updates" >> "$R/wiki/queue/9.steps"
git init -q --bare "$T/o.git"
g init -q -b main && g remote add origin "$T/o.git"
g add -A && g commit -qm base && g push -q origin HEAD:main
g fetch -q
printf '#!/bin/sh\necho "gh $*" >> %s/calls\n' "$T" > "$T/gh"
printf '[ "$1 $2" = "pr list" ] && echo "[]"\nexit 0\n' >> "$T/gh"
chmod +x "$T/gh"
export APPROVAL_QUEUE_TEST=1 REPO_DIR=$R REF=origin/main
export GH=$T/gh REPO=OWNER/NAME MAINT_RESULT_DIR=$S
retire() {
python3 -I - "$Q" "$@" <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("aq", sys.argv[1])
s = importlib.util.spec_from_loader("aq", l)
m = importlib.util.module_from_spec(s)
l.exec_module(m); m.retire_steps([int(a) for a in sys.argv[2:]])
PY
}
br() { git -C "$T/o.git" for-each-ref --format='%(refname:short)' \
  "refs/heads/retire-steps-$1-*" | tail -n 1; }
show() { git -C "$T/o.git" show "$(br "$1"):$2" 2>/dev/null; }
# (a)
: > "$T/calls"; retire 5 2>/dev/null
ok "a: PR opened" 'grep -q "pr create --head retire-steps-5-" "$T/calls"'
ok "a: test deleted" '! show 5 tests/test_queue_5_steps.sh >/dev/null'
ok "a: allow-list line dropped" \
  '! show 5 tests/hermetic-header-allowlist.txt | grep -q queue_5'
ok "a: other allow-list lines kept" \
  'show 5 tests/hermetic-header-allowlist.txt | grep -qx tests/a.sh'
# (b)
: > "$T/calls"; err=$(retire 6 5 2>&1)
ok "b: read card: no PR" '! grep -q "head retire-steps-6-" "$T/calls"'
ok "b: other card still retired" \
  'grep -q "pr create --head retire-steps-5-" "$T/calls"'
ok "b: says who reads it" \
  'echo "$err" | grep -q "6 not retired.*tools/repin"'
: > "$T/calls"; retire 7 2>/dev/null
ok "b: wiki mention only: PR opened" \
  'grep -q "pr create --head retire-steps-7-" "$T/calls"'
ok "b: wiki-named test deleted" \
  '! show 7 tests/test_queue_7_steps.sh >/dev/null'
# (c)
: > "$T/calls"; err=$(retire 9 2>&1)
ok "c: no result: no PR" '! grep -q "pr create" "$T/calls"'
ok "c: says it waits" 'echo "$err" | grep -q "9 not retired yet"'
printf '# Maintenance 1 UTC: updates\nABORTED: x\n' \
  > "$S/maintenance-result.md"
: > "$T/calls"; retire 9 2>/dev/null
ok "c: aborted: no PR" '! grep -q "pr create" "$T/calls"'
printf '# Maintenance 2 UTC: openscap\nDone (exit 0). x\n' \
  > "$S/maintenance-result.md"
: > "$T/calls"; retire 9 2>/dev/null
ok "c: other job's result: no PR" '! grep -q "pr create" "$T/calls"'
printf '# Maintenance 3 UTC: updates\n- updates: ok\n' \
  > "$S/maintenance-result.md"
: > "$T/calls"; retire 9 2>/dev/null
ok "c: still running: no PR" '! grep -q "pr create" "$T/calls"'
printf 'Done (exit 0). x\n' >> "$S/maintenance-result.md"
mv "$S/maintenance-result.md" "$S/maintenance-result.md.shown"
: > "$T/calls"; retire 9 2>/dev/null
ok "c: done (shown copy): PR opened" \
  'grep -q "pr create --head retire-steps-9-" "$T/calls"'
if [ $fails = 0 ]; then echo "PASS: test_approval_queue_retire"
else echo "FAILED: $fails"; exit 1; fi
