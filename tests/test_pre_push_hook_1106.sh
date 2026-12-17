#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for .githooks/pre-push and tools/enable-pre-push-hook (#1106) in a
# scratch repo with the real run-local-tests, the orphan check, shellcheck.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
R=$T/r
mkdir -p "$R/tools/local-tests.d" "$R/tests" "$R/.githooks" "$R/.github/workflows"
cp "$D/tools/run-local-tests" "$D/tools/enable-pre-push-hook" "$R/tools/"
cp "$D/tools/local-tests.d/orphan-new-tests-762.conf" "$R/tools/local-tests.d/"
cp "$D/tests/test_no_orphan_tests.sh" "$R/tests/"
cp "$D/.githooks/pre-push" "$R/.githooks/"
: >"$R/.github/workflows/test-modules.yml"; : >"$R/tools/ci-only-tests.txt"
printf 'tests/test_no_orphan_tests.sh\n' >"$R/tools/ci-only-tests.txt"
cd "$R" || exit 2
git init -q . && git config user.email t@x && git config user.name t
git add -A && git commit -qm base && git update-ref refs/remotes/origin/main HEAD
export RUN_LOCAL_TESTS_LOCK=$T/lock RUN_LOCAL_TESTS_HELD='' HOME=$T
Z=0000000000000000000000000000000000000000
push() { # run the hook as git would: stdin "lref lsha rref rsha"
  out=$(echo "refs/heads/b $(git rev-parse HEAD) refs/heads/b ${1:-$Z}" | .githooks/pre-push 2>&1); rc=$?; }
reset() { git reset -q --hard "$(git rev-parse origin/main)"; git clean -qfd; }

printf '#!/bin/bash\necho hi\n' >tests/test_orphan_x.sh
git add -A && git commit -qm orphan
push
t "orphan test blocks the push" '[ $rc = 1 ] && grep -q "FAIL orphan test: tests/test_orphan_x.sh" <<<"$out"'
t "message names --no-verify" 'grep -q -- "--no-verify" <<<"$out"'
reset

printf '#!/bin/bash\nlocal x\n\n' >tools/bad-sh
git add -A && git commit -qm warn
push
t "shellcheck warning blocks the push" '[ $rc = 1 ] && grep -q "FAIL shellcheck: tools/bad-sh" <<<"$out"'
reset

printf '#!/bin/bash\necho "$1"\n' >tools/good-sh; chmod +x tools/good-sh
git add -A && git commit -qm clean
push
t "clean push passes" '[ $rc = 0 ] && [ -z "$out" ]'
reset

printf '#!/bin/bash\nlocal x\n\n' >tools/bad-sh
git add -A && git commit -qm warn
PRE_PUSH_RUNNER=$T/nope push
t "missing runner: message, push allowed" '[ $rc = 0 ] && grep -q "not found" <<<"$out"'

# existing remote branch: only the new range is tested
old=$(git rev-parse HEAD)
printf '#!/bin/bash\necho "$1"\n' >tools/good2; git add -A; git commit -qm more
push "$old"
t "range from remote sha skips already-pushed warning" '[ $rc = 0 ]'
out=$(echo "refs/heads/b $Z refs/heads/b $old" | .githooks/pre-push 2>&1)
t "branch delete passes" '[ $? = 0 ]'
reset

t "enable: sets core.hooksPath" 'tools/enable-pre-push-hook "$R" >/dev/null && [ "$(git config --local core.hooksPath)" = .githooks ]'
t "enable: second run silent no-op" '[ -z "$(tools/enable-pre-push-hook "$R")" ]'
t "enable: no .githooks fails" '! tools/enable-pre-push-hook "$T" 2>/dev/null'
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
