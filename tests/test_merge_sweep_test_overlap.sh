#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2154  # checks are eval strings
# #3800: a test file main added or changed counts as a shared file
# when run-local-tests --list names it for the PR's files (the PR's
# CI never ran it). Fake gh compare rows (prf/mainf), fake --list.
# shellcheck source=lib/merge-green-setup.sh
. "$(dirname "$0")/lib/merge-green-setup.sh"
unset REFRESH_CAP
cat >"$T/bin/rlt" <<X
#!/bin/bash
echo "\$*" >>"$T/rlt.log"
[ -e "$T/rlt.rc" ] && exit 1
echo "bash tests/test_mapped.sh"
X
chmod +x "$T/bin/rlt"; export RUN_LOCAL_TESTS_CMD=$T/bin/rlt
upd() { grep -q "^pr update-branch $1 " "$T/gh.log" 2>/dev/null; }
printf 'tools/new-tool\n' >"$T/prf"
reset; rm -f "$T/rlt.rc"; echo 3 >"$T/behind"
printf 'tests/test_mapped.sh\n' >"$T/mainf"; go
t "mapped test from main: update, no merge" 'upd 12 && ! merged'
t "refresh line names the test" 'grep -q "shared tests/test_mapped.sh; branch updated" <<<"$out"'
t "--list asked for the PR files" 'grep -q "^--list tools/new-tool" "$T/rlt.log"'
reset; echo 3 >"$T/behind"
printf 'tests/test_other.sh\n' >"$T/mainf"; go
t "unrelated test: merged on green" 'merged && ! upd 12 && grep -q "no shared file: merging on green" <<<"$out"'
reset; echo 3 >"$T/behind"; : >"$T/rlt.rc"
printf 'tests/test_other.sh\n' >"$T/mainf"; go
t "--list exits 1: no merge" '! merged && upd 12'
reset; rm -f "$T/rlt.rc" "$T/rlt.log"; echo 3 >"$T/behind"
printf 'wiki/x.md\n' >"$T/mainf"; go
t "no test from main: --list not run" 'merged && [ ! -e "$T/rlt.log" ]'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
