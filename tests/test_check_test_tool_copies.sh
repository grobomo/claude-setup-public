#!/bin/bash
# #1480: tools/check-test-tool-copies finds a test that copies a tool
# without the files it imports (fake tree), and run-local-tests runs
# the tests that copy a changed tool.
D=$(cd "$(dirname "$0")/.." && pwd)
CK=${CK:-$D/tools/check-test-tool-copies}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
R=$T/r; mkdir -p "$R/tools" "$R/tests"
printf "import b_mod  # why: a comment\\nfrom os import path\\n" >"$R/tools/a-tool"
printf 'import c_mod as c, sys\n' >"$R/tools/b_mod.py"
printf 'x = 1\n' >"$R/tools/c_mod.py"
printf '#!/bin/sh\n. "$HERE/lib.sh"\n' >"$R/tools/sh-tool"
printf 'y=1\n' >"$R/tools/lib.sh"

t() { printf '%s\n' "$2" >"$R/tests/$1.sh"; }
run() { python3 -I "$CK" "$R" "$@" 2>&1; }

t test_t1 'cp "$D/tools/a-tool" "$T/tools/"'
out=$(run); rc=$?
{ [ $rc -eq 1 ] && grep -q "MISSING test test_t1.sh: a-tool needs b_mod.py" <<<"$out"; } \
  && ok "missing direct import -> 1" || no "direct: rc=$rc $out"
grep -q "MISSING test test_t1.sh: a-tool needs c_mod.py" <<<"$out" \
  && ok "the import of the import is named too (transitive)" || no "transitive: $out"

t test_t1 'cp "$D/tools/a-tool" "$D/tools/b_mod.py" "$T/tools/"'
out=$(run); rc=$?
grep -q "c_mod.py" <<<"$out" && [ $rc -eq 1 ] \
  && ok "transitive import missing -> 1" || no "transitive: rc=$rc $out"

t test_t1 'cp "$D/tools/a-tool" "$D/tools/b_mod.py" \
   "$D/tools/c_mod.py" "$T/tools/"'
out=$(run); rc=$?
[ $rc -eq 0 ] && ok "full copy over a continuation line -> 0" || no "full: rc=$rc $out"

t test_t1 'cp "$D/tools/sh-tool" "$T/tools/"'
out=$(run); rc=$?
{ [ $rc -eq 1 ] && grep -q "sh-tool needs lib.sh" <<<"$out"; } \
  && ok "shell source missing -> 1" || no "shell: rc=$rc $out"
t test_t1 'cd x && cp "$D/tools/sh-tool" "$D/tools/lib.sh" "$T/tools/"'
run >/dev/null; [ $? -eq 0 ] && ok "shell source copied -> 0" || no "shell full"

t test_t1 'cp "$D/tools/c_mod.py" "$T/"'
run >/dev/null; [ $? -eq 0 ] && ok "a tool with no imports -> 0" || no "leaf"

t test_t1 'cp "$D/tools/a-tool" "$T/tools/"'
t test_t2 'echo hi'
out=$(run --tests-copying tools/a-tool)
[ "$out" = "tests/test_t1.sh" ] && ok "--tests-copying lists only the copier" || no "copying: $out"

# run-local-tests adds the test that copies a changed tool (no conf line).
G=$T/g; mkdir -p "$G/tools/local-tests.d" "$G/tests"
cp "$D/tools/run-local-tests" "$CK" "$G/tools/"
cp "$R/tools/a-tool" "$R/tools/b_mod.py" "$G/tools/"
cp "$R/tests/test_t1.sh" "$G/tests/"
: >"$G/tools/local-tests.d/x.conf"
out=$(cd "$G" && LOCAL_TESTS_CONF="$G/tools/local-tests.d" python3 -I tools/run-local-tests --list tools/a-tool 2>&1)
grep -qx "bash tests/test_t1.sh" <<<"$out" \
  && ok "run-local-tests runs the test that copies a changed tool" || no "rlt: $out"

# The real tree is clean.
out=$(python3 -I "$CK") && ok "real tree: $out" || no "real tree: $out"
exit $fail
