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
# load by path (#2376), like modules/pain/sensors/state-mismatch
mkdir -p "$T/modules/pain/sensors" "$T/modules/sync"
cat > "$T/modules/pain/sensors/sm" <<'PY'
#!/usr/bin/env python3
import importlib.util, os
HERE = os.path.dirname(os.path.abspath(__file__))
_s = importlib.util.spec_from_file_location("sync", os.path.join(HERE, "..", "..", "sync", "sync.py"))
_t = importlib.util.spec_from_file_location("x", os.path.join(HERE, name))
PY
printf 'X = 1\n' > "$T/modules/sync/sync.py"
pin() { echo "gsu-file $1 /opt/claude-setup/$1 $(printf 0%.0s $(seq 64))"; }
pin modules/m/main.py > "$T/wiki/queue/miss.steps"
{ pin modules/m/main.py; pin modules/m/helper.py; } > "$T/wiki/queue/full.steps"
pin modules/m/std.py > "$T/wiki/queue/std.steps"
pin modules/m/run.sh > "$T/wiki/queue/sh.steps"
pin modules/pain/sensors/sm > "$T/wiki/queue/pmiss.steps"
{ pin modules/pain/sensors/sm; pin modules/sync/sync.py; } > "$T/wiki/queue/pfull.steps"
o=$($C --root "$T" "$T/wiki/queue/pmiss.steps"); ok $? 1 "unpinned load by path fails"
echo "$o" | grep -q 'loads modules/sync/sync.py by path -> not pinned'; ok $? 0 "names the path-loaded file"
o=$($C --root "$T" "$T/wiki/queue/pfull.steps"); ok $? 0 "pinned load by path passes"
echo "$o" | grep -q 'could not be resolved, skipped'; ok $? 0 "unresolved load is reported as skipped"
# SourceFileLoader (#2383)
cat > "$T/modules/m/sfl.py" <<'PY'
import importlib.machinery, os
HERE = os.path.dirname(__file__)
L = importlib.machinery.SourceFileLoader("h", os.path.join(HERE, "helper.py"))
PY
printf 'import importlib.machinery, os\nHERE = os.path.dirname(__file__)\nL = importlib.machinery.SourceFileLoader("o", os.path.join(HERE, "..", "..", "..", "outside.py"))\n' > "$T/modules/m/out.py"
pin modules/m/sfl.py > "$T/wiki/queue/smiss.steps"
{ pin modules/m/sfl.py; pin modules/m/helper.py; } > "$T/wiki/queue/sfull.steps"
pin modules/m/out.py > "$T/wiki/queue/out.steps"
o=$($C --root "$T" "$T/wiki/queue/smiss.steps"); ok $? 1 "unpinned SourceFileLoader load fails"
echo "$o" | grep -q 'loads modules/m/helper.py by path -> not pinned'; ok $? 0 "names the SourceFileLoader file"
$C --root "$T" "$T/wiki/queue/sfull.steps" >/dev/null; ok $? 0 "pinned SourceFileLoader load passes"
o=$($C --root "$T" "$T/wiki/queue/out.steps"); ok $? 1 "load outside the repo fails"
echo "$o" | grep -q 'outside the repo'; ok $? 0 "names the outside load"
$C --root "$T" "$T/wiki/queue/miss.steps" >/dev/null; ok $? 1 "missing import fails"
$C --root "$T" "$T/wiki/queue/full.steps" >/dev/null; ok $? 0 "full set passes"
$C --root "$T" "$T/wiki/queue/std.steps" >/dev/null; ok $? 0 "stdlib import ignored"
$C --root "$T" "$T/wiki/queue/sh.steps" >/dev/null; ok $? 1 "unpinned sourced file fails"
out=$($C); known=$(cat "$R/tests/steps-pins-known-fails.txt")
new=$(echo "$out" | grep '^FAIL:' | sed 's/^FAIL: //' | grep -vxF "$known")
[ -z "$new" ]; ok $? 0 "real steps files: no new failures${new:+ ($new)}"
[ "$fails" = 0 ] && echo "PASS" && exit 0
exit 1
