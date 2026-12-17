#!/bin/sh
# Leak check (#1000): test_run_role_agent.sh must remove its temp dir.
# Runs it with its own empty TMPDIR; anything left there is a leak.
# TEST_SCRIPT overrides the script (used for the mutation check).
set -eu
H=$(cd "$(dirname "$0")" && pwd)
S=${TEST_SCRIPT:-$H/test_run_role_agent.sh}
X=$(mktemp -d)
trap 'rm -rf "$X"' EXIT
mkdir "$X/tmp"
TMPDIR=$X/tmp sh "$S" > "$X/out" 2>&1 || {
    echo "FAIL inner test failed"; tail -5 "$X/out"; exit 1; }
n=$(ls -A "$X/tmp" | wc -l)
if [ "$n" -ne 0 ]; then
    echo "FAIL $n temp entries left behind"; exit 1
fi
echo "ok   no temp dir left behind"
