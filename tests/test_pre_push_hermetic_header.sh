#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4199 (RCA 0071): pre-push refuses a pushed tests/*.sh without the
# hermetic header, grep only (runner stubbed: no suite run).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
R=$T/r; mkdir -p "$R/tests" "$R/.githooks"
cp "$D/.githooks/pre-push" "$R/.githooks/"
printf '#!/bin/bash\nexit 0\n' > "$T/runner"; chmod +x "$T/runner"
echo tests/test_old.sh > "$R/tests/hermetic-header-allowlist.txt"
cd "$R" || exit 2
git init -q . && git config user.email t@x && git config user.name t
git add -A && git commit -qm base
git update-ref refs/remotes/origin/main HEAD
export PRE_PUSH_RUNNER=$T/runner
Z=0000000000000000000000000000000000000000
push() {
  out=$(echo "refs/heads/b $(git rev-parse HEAD) refs/heads/b $Z" \
    | .githooks/pre-push 2>&1); rc=$?
}
reset() { git reset -q --hard origin/main; git clean -qfd; }
add() { printf '%b' "$2" > "tests/$1"; git add -A; git commit -qm x; }
H='. "$(dirname "$0")/lib/hermetic-header.sh"\n'

add test_x.sh 'echo x\n'; push
[ "$rc" = 1 ] && grep -q 'test_x.sh: no hermetic header' <<<"$out" \
  && grep -q 'tests/lib/hermetic-header.sh' <<<"$out" \
  && ok "headerless new test refused" \
  || bad "headerless new test: rc=$rc $out"
reset
add test_x.sh "${H}echo x\n"; push
[ "$rc" = 0 ] && ok "test with the header allowed" \
  || bad "header test refused: $out"
reset
add test_old.sh 'echo old\n'; push
[ "$rc" = 0 ] && ok "allow-listed test allowed" \
  || bad "allow-listed refused: $out"
reset
mkdir -p tests/lib; add lib/x.sh 'echo lib\n'; push
[ "$rc" = 0 ] && ok "tests/lib/*.sh not checked" \
  || bad "lib file refused: $out"
# Same pattern as the suite rule (one rule, not two).
p="grep -q 'lib/hermetic-header\\.sh'"
grep -qF "$p" "$D/.githooks/pre-push" \
  && grep -qF "$p" "$D/tests/test_tests_have_hermetic_header.sh" \
  && ok "hook and suite use the same pattern" \
  || bad "pattern differs from test_tests_have_hermetic_header.sh"
exit "$fail"
