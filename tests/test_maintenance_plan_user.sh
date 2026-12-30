#!/bin/bash
# Test (#4144): the maintenance runner takes Claude's account from PLANUSER=
# of the gsu conf (USER= is the gsu human account), falls back to USER= only
# without PLANUSER=, and takes WORKERS= from the conf. Fake id and getent on
# PATH: getent records the account the runner looks up; "bogus" job exits
# right after, before anything waits or runs.
# Usage: bash tests/test_maintenance_plan_user.sh [SCRIPT]
# shellcheck disable=SC2016  # checks and fake scripts are strings run later
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/modules/system/maintenance/run-maintenance-while-claude-stopped.sh}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin"
printf '#!/bin/sh\n[ "$1" = -u ] && { echo 0; exit 0; }\nexec /usr/bin/id "$@"\n' > "$T/bin/id"
printf '#!/bin/sh\necho "$2" > "%s/looked-up"; echo "$2:x:1:1::%s/home:/bin/sh"\n' "$T" "$T" > "$T/bin/getent"
chmod +x "$T/bin"/*
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1 (looked up: $(cat "$T/looked-up" 2>/dev/null))"; fail=$((fail+1)); fi; }
run() {  # run CONFTEXT: runner against a fake conf, no MAINT_USER
  printf '%s' "$1" > "$T/conf"; rm -f "$T/looked-up"
  env -u MAINT_USER -u WORKERS PATH="$T/bin:$PATH" MAINT_CONF="$T/conf" LOGROOT="$T/log" JOBDIR="$T/j" sh "$S" bogus >"$T/out" 2>&1
}
run $'USER=a\nPLANUSER=b\nWORKERS=w1 w2\n'
check "1 USER=a and PLANUSER=b: the runner uses b" '[ "$(cat $T/looked-up)" = b ]'
run $'USER=a\n'
check "2 no PLANUSER=: falls back to USER=" '[ "$(cat $T/looked-up)" = a ]'
run $'WORKERS=w1\n'
check "3 neither: refused with a message" '[ ! -e $T/looked-up ] && grep -q "no user" $T/out'
check "4 WORKERS comes from the conf, not a hard-coded list" '! grep -q "WORKERS:-claude2" "$S" && grep -q "conf_get WORKERS" "$S"'
echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
