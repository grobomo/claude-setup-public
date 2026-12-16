#!/bin/bash
# Tests for tools/check-test-env-leaks (#770): a stub conf with one
# leaking test, one clean test and one that always fails.
# Env: CK=path of the tool (default: this repo's), for mutants.
# shellcheck disable=SC2016  # check strings are single-quoted: eval
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
CK=${CK:-$D/tools/check-test-env-leaks}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
check() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
# Stubs: leak.sh fails when SUDO_USER is set (the #769 bug);
# clean.sh unsets it first (the fix); bad.sh always fails.
printf '#!/bin/bash\n[ -z "${SUDO_USER:-}" ]\n' > "$T/leak.sh"
printf '#!/bin/bash\nunset SUDO_USER\n[ -z "${SUDO_USER:-}" ]\n' > "$T/clean.sh"
printf '#!/bin/bash\nexit 1\n' > "$T/bad.sh"
printf 'a/\tbash %s/leak.sh\na/\tbash %s/clean.sh\nb/\tbash %s/bad.sh\n' \
  "$T" "$T" "$T" > "$T/conf"
export LOCAL_TESTS_CONF=$T/conf
# The inherited env must not change the result of this test either.
export SUDO_USER=someone
# shellcheck disable=SC2034  # rc is read inside check (eval)
r() { "$CK" "$@" >"$T/o" 2>&1; rc=$?; }

r "$T/leak.sh" "$T/clean.sh"
check "T1 leaking stub: LEAK line, clean=pass odd=fail" 'grep -q "^LEAK bash $T/leak.sh (clean=pass odd=fail)" "$T/o"'
check "T2 clean stub: ok line" 'grep -q "^ok   bash $T/clean.sh (same: pass)" "$T/o"'
check "T3 a leak: exit 1, summary counts it" '[ $rc = 1 ] && grep -q "^1 leak(s) in 2 command(s)" "$T/o"'
r "$T/clean.sh"
check "T4 subset: only the named test runs, exit 0" '[ $rc = 0 ] && [ "$(grep -c "^ok\|^LEAK" "$T/o")" = 1 ]'
r "$T/bad.sh"
check "T5 fails both times: not a leak" '[ $rc = 0 ] && grep -q "^ok   bash $T/bad.sh (same: fail)" "$T/o"'
r --list "$T/leak.sh"
check "T6 --list prints the command, runs nothing" '[ $rc = 0 ] && [ "$(cat "$T/o")" = "bash $T/leak.sh" ]'
r
check "T7 no args: every command" '[ $rc = 1 ] && grep -q "in 3 command(s)" "$T/o"'
r "$T/none.sh"
check "T8 no match: exit 2" '[ $rc = 2 ]'
r --bogus
check "T9 unknown flag: exit 2" '[ $rc = 2 ]'
printf '#!/bin/bash\n[ -z "${SUDO_USER:-}" ] || sleep 5\n' > "$T/slow.sh"
printf 'a/\tbash %s/slow.sh\n' "$T" > "$T/conf2"
LOCAL_TESTS_CONF=$T/conf2 CHECK_ENV_LEAKS_TIMEOUT=1 r "$T/slow.sh"
check "T10 timeout counts as fail" '[ $rc = 1 ] && grep -q "(clean=pass odd=fail)" "$T/o"'
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
