#!/bin/bash
# shellcheck disable=SC2034,SC2016  # vars are read in eval'd check strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4637: route-start WORKER --peer-verify starts a run keyed
# "peer-verify": prompt names the picker, no card text, STOP honoured.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/st"
printf '#!/bin/bash\necho "$*" >>"%s/launch.log"\n' "$T" > "$T/bin/aw"
chmod +x "$T/bin/aw"
export AS_WORKER=$T/bin/aw ROUTE_SCOPE='' ROUTE_OUT=$T/ro STATE_DIR=$T/st
rs() { python3 -I "$ROOT/tools/route-start" "$@" 2>&1; }
out=$(rs claude2 --peer-verify); rc=$?
check "1 starts: rc 0, prints PID STARTTIME" '[ $rc = 0 ] && [[ $out =~ ^[0-9]+\ [0-9]+$ ]]'
check "2 prompt names the picker for this worker" 'grep -q "tools/pick-peer-verify --worker claude2" "$T/ro/peer-verify.prompt"'
check "3 prompt forbids edits and merges" 'grep -q "Never edit code, never push, never merge" "$T/ro/peer-verify.prompt"'
check "4 launched as route-peer-verify" 'grep -q "claude2 route-peer-verify" "$T/launch.log"'
touch "$T/st/STOP-ALL"
out=$(rs claude2 --peer-verify); rc=$?
check "5 STOP-ALL: rc 3, no start" '[ $rc = 3 ]'
rm "$T/st/STOP-ALL"
out=$(rs evil --peer-verify); rc=$?
check "6 bad worker name refused" '[ $rc != 0 ]'
echo "passed $pass failed $fail"; [ "$fail" = 0 ]
