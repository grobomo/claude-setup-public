#!/bin/bash
# #2465: test of tests/test_every_readme_is_checked.sh on a temp repo:
# an unregistered README fails, a skip line fixes it, a stale or
# bad "checked by" line fails.
D=$(cd "$(dirname "$0")/.." && pwd)
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
cd "$W" && git init -q . && mkdir -p tests a b
printf "LIST='\nb/README.md\ttop\tb\n'\n" > tests/test_readmes_name_their_parts.sh
: > b/README.md; : > a/README.md; : > tests/readme-checks-skip.txt
git add -A
T=$D/tests/test_every_readme_is_checked.sh
fail=0
run() { ROOT=$W bash "$T" >/dev/null 2>&1; }
run && { echo "FAIL: unregistered README passed"; fail=1; }
printf 'a/README.md\tno parts to list\n' > tests/readme-checks-skip.txt
run || { echo "FAIL: skip line did not pass"; fail=1; }
printf 'a/README.md\tno parts\ngone/README.md\tx\n' > tests/readme-checks-skip.txt
run && { echo "FAIL: stale line passed"; fail=1; }
printf 'a/README.md\tchecked by tests/nope.sh\n' > tests/readme-checks-skip.txt
run && { echo "FAIL: missing test passed"; fail=1; }
printf 'a/README.md\n' > tests/readme-checks-skip.txt
run && { echo "FAIL: no reason passed"; fail=1; }
printf 'b/README.md\tdup\na/README.md\tr\n' > tests/readme-checks-skip.txt
run && { echo "FAIL: skip line for a listed README passed"; fail=1; }
[ $fail = 0 ] && echo "ok: the register test catches all 6 cases"
exit $fail
