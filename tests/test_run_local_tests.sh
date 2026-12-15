#!/bin/bash
# Tests for tools/run-local-tests (#287): path -> test mapping, exit codes.
# shellcheck disable=SC2016  # check strings are single-quoted on purpose: check() evals them
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RT=${RT:-$D/tools/run-local-tests}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
check() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
export LOCAL_TESTS_CONF=$T/conf
printf 'a/\ttrue\nb/\tfalse\nc/\techo C\n# note\nc/x\techo C\n' > "$T/conf"
# shellcheck disable=SC2034  # rc is read inside check (eval)
r() { "$RT" "$@" >"$T/o" 2>&1; rc=$?; }

r a/f; check "T1 match, passing test: exit 0" '[ $rc = 0 ] && grep -q "^ok   true" "$T/o"'
r b/f; check "T2 failing test: exit 1, FAIL line" '[ $rc = 1 ] && grep -q "^FAIL false" "$T/o"'
r z/f; check "T3 no match: exit 0, nothing run" '[ $rc = 0 ] && [ ! -s "$T/o" ]'
r --list a/f b/f; check "T4 --list prints, runs nothing" '[ $rc = 0 ] && [ "$(cat "$T/o")" = "$(printf "true\nfalse")" ]'
r c/x c/y; check "T5 same command twice runs once" '[ "$(grep -c "^ok   echo C" "$T/o")" = 1 ]'
r --bogus; check "T6 unknown flag: exit 2" '[ $rc = 2 ]'
LOCAL_TESTS_CONF=$T/none r a/f; check "T7 missing conf: exit 2" '[ $rc = 2 ]'
# T8: no args uses git diff vs BASE in a throwaway repo
G=$T/g; mkdir -p "$G/tools" "$G/a"; cp "$RT" "$G/tools/run-local-tests"
git -C "$G" init -q -b main; git -C "$G" -c user.name=t -c user.email=t@e commit -q --allow-empty -m i
git -C "$G" checkout -q -b w; echo x > "$G/a/f"; git -C "$G" add a/f
RT=$G/tools/run-local-tests BASE=main r
check "T8 no args: staged change in a/ runs its test" '[ $rc = 0 ] && grep -q "^ok   true" "$T/o"'
# T9-T11: the default is the directory tools/local-tests.d/*.conf
# (sorted), plus the old tools/local-tests.conf if it still exists (#489).
mkdir -p "$G/tools/local-tests.d"
printf 'a/\techo B\n' > "$G/tools/local-tests.d/b.conf"
printf 'a/\techo A\n' > "$G/tools/local-tests.d/a.conf"
printf 'a/\techo X\n' > "$G/tools/local-tests.d/notes.txt"
export -n LOCAL_TESTS_CONF; unset LOCAL_TESTS_CONF
RT=$G/tools/run-local-tests; r --list a/f
check "T9 dir: every *.conf, sorted, other files ignored" '[ "$(cat "$T/o")" = "$(printf "echo A\necho B")" ]'
printf 'a/\techo OLD\n' > "$G/tools/local-tests.conf"
r --list a/f
check "T10 old conf still read, after the dir" '[ "$(cat "$T/o")" = "$(printf "echo A\necho B\necho OLD")" ]'
rm -rf "$G/tools/local-tests.d" "$G/tools/local-tests.conf"
r --list a/f
check "T11 no conf at all: exit 2" '[ $rc = 2 ]'
# T12-T14 (#565): a failure always names the suite and why
printf 'a/\tprintf "\\377\\376bad\\n"; exit 3\nb/\tkill -9 $$\n' > "$T/conf2"
LOCAL_TESTS_CONF=$T/conf2 r a/f
check "T12 non-UTF-8 output: FAIL line, exit 1, no traceback" '[ $rc = 1 ] && grep -q "^FAIL printf" "$T/o" && grep -q "^       exit 3" "$T/o" && ! grep -q Traceback "$T/o"'
LOCAL_TESTS_CONF=$T/conf2 r b/f
check "T13 killed suite: FAIL line names it" '[ $rc = 1 ] && grep -q "^FAIL kill" "$T/o" && grep -q "^       exit -9" "$T/o"'
printf 'a/\techo boom >&2; exit 4\n' > "$T/conf3"
LOCAL_TESTS_CONF=$T/conf3 r a/f
check "T14 no marker line: output tail shown" '[ $rc = 1 ] && grep -q "^FAIL echo boom" "$T/o" && grep -q "  boom" "$T/o"'
# T15 (#610): a test that reads stdin gets EOF, never hangs
printf 'a/\tcat >/dev/null\n' > "$T/conf4"
# rc is read inside the check string (eval), which shellcheck cannot see
# shellcheck disable=SC2034
r_open() { timeout 10 "$RT" "$@" >"$T/o" 2>&1 < <(sleep 30); rc=$?; }  # stdin held open
LOCAL_TESTS_CONF=$T/conf4 r_open a/f
check "T15 suite reading stdin finishes (stdin is /dev/null)" '[ $rc = 0 ] && grep -q "^ok   cat" "$T/o"'
echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
