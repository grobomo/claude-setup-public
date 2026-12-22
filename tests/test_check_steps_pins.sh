#!/bin/bash
# Tests tools/check-steps-pins (#2175): fixtures, then the real repo.
# Real steps files listed in tests/steps-pins-known-fails.txt may fail
# (each has a card); any other failure fails here.
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
C="python3 -I $R/tools/check-steps-pins"
fails=0
ok() { if [ "$1" = "$2" ]; then echo "ok: $3"; else echo "FAIL: $3 (want $2 got $1)"; fails=$((fails+1)); fi; }
mkdir -p "$T/tools" "$T/modules/m" "$T/wiki/queue"
printf 'import os, json\nimport helper\n' > "$T/modules/m/main.py"
printf 'X = 1\n' > "$T/modules/m/helper.py"
printf 'import os, json\n' > "$T/modules/m/std.py"
printf '#!/bin/sh\n. ./lib.sh\n' > "$T/modules/m/run.sh"
printf 'x=1\n' > "$T/modules/m/lib.sh"
pin() { echo "gsu-file $1 /opt/claude-setup/$1 $(printf 0%.0s $(seq 64))"; }
pin modules/m/main.py > "$T/wiki/queue/miss.steps"
{ pin modules/m/main.py; pin modules/m/helper.py; } > "$T/wiki/queue/full.steps"
pin modules/m/std.py > "$T/wiki/queue/std.steps"
pin modules/m/run.sh > "$T/wiki/queue/sh.steps"
$C --root "$T" "$T/wiki/queue/miss.steps" >/dev/null; ok $? 1 "missing import fails"
$C --root "$T" "$T/wiki/queue/full.steps" >/dev/null; ok $? 0 "full set passes"
$C --root "$T" "$T/wiki/queue/std.steps" >/dev/null; ok $? 0 "stdlib import ignored"
$C --root "$T" "$T/wiki/queue/sh.steps" >/dev/null; ok $? 1 "unpinned sourced file fails"
out=$($C); known=$(cat "$R/tests/steps-pins-known-fails.txt")
new=$(echo "$out" | grep '^FAIL:' | sed 's/^FAIL: //' | grep -vxF "$known")
[ -z "$new" ]; ok $? 0 "real steps files: no new failures${new:+ ($new)}"
[ "$fails" = 0 ] && echo "PASS" && exit 0
exit 1
