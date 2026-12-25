#!/bin/bash
# #2951: pre-push runs the README name checks. A fixture repo gets a new
# shellcheck disable=SC2034,SC2016  # rc is read in check (eval); check strings are single-quoted on purpose
# file under modules/backup with no README bullet; `run-local-tests
# --pre-push` must exit 1 and name the README. With the bullet: exit 0.
set -u
# a git hook (pre-push) exports GIT_DIR; the fixture must not use it (#1287)
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)
unset RUN_LOCAL_TESTS_JOBS
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
check() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
F=$T/fx
mkdir -p "$F/tools" "$F/tests" "$F/modules/backup"
cp "$D/tools/run-local-tests" "$F/tools/"
cp "$D/tests/test_readmes_name_their_parts.sh" "$F/tests/"
printf '# Backup\n\n- `old.sh`: the old part\n' > "$F/modules/backup/README.md"
: > "$F/modules/backup/old.sh"
: > "$F/modules/backup/new.sh"
printf 'zz/\ttrue\n' > "$T/conf"
run() {
  (cd "$F" && ONLY=modules/backup/README.md RUN_LOCAL_TESTS_SHELLCHECK=0 \
    LOCAL_TESTS_CONF=$T/conf tools/run-local-tests --pre-push modules/backup/new.sh) >"$T/o" 2>&1
  rc=$?
}
run
check "T1 file without bullet: exit 1" '[ $rc = 1 ]'
check "T2 output names the README and the part" 'grep -q "modules/backup/README.md has no bullet head naming .new.sh" "$T/o"'
printf -- '- `new.sh`: the new part\n' >> "$F/modules/backup/README.md"
run
check "T3 with the bullet: exit 0" '[ $rc = 0 ]'
check "T4 STATIC lists both README checks" 'grep -q "bash tests/test_readmes_name_their_parts.sh" "$D/tools/run-local-tests" && grep -q "bash tests/test_infra_readme_parts.sh" "$D/tools/run-local-tests"'
echo "$pass passed, $fail failed"
[ $fail = 0 ]
