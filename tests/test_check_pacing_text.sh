#!/bin/bash
# Tests tools/check-pacing-text (#3716).
set -u
T=$(cd "$(dirname "$0")/../tools" && pwd)/check-pacing-text
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
fail=0
check() { # NAME CONDITION-RESULT
  if [ "$2" = 0 ]; then echo "PASS: $1"
  else echo "FAIL: $1: rc=$rc $out"; fail=1; fi
}
mkdir -p "$d/a/wiki/howto" "$d/a/tools"
echo "Then wait for the 15-min tick." > "$d/a/wiki/howto/x.md"
: > "$d/a/tools/check-pacing-text.allow"
out=$("$T" "$d/a"); rc=$?
[ $rc -eq 1 ] && grep -q 'wiki/howto/x.md' <<<"$out"
check "hit exits 1 naming file" $?
echo "wiki/howto/x.md: own schedule: test" \
  > "$d/a/tools/check-pacing-text.allow"
out=$("$T" "$d/a"); rc=$?
check "allowed hit exits 0" "$rc"
mkdir -p "$d/b/modules"
echo "runs every minute" > "$d/b/modules/r.md"
out=$("$T" "$d/b"); rc=$?
check "no hit exits 0" "$rc"
exit $fail
