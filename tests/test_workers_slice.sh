#!/bin/bash
# #1622: the worker slice is rendered from MemTotal, and every worker
# start puts its scope in it. Safe anywhere: no systemd, no root.
R=$(cd "$(dirname "$0")/.." && pwd)
S=$R/modules/claude/continuous-work/render-workers-slice.sh
fails=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }
val() { sh "$S" "$1" | sed -n "s/^$2=//p"; }
# 2G: 2048*70/100=1433-320=1113; 4G: 2867-320=2547; 8G: 5734-320=5414
chk "2G max"  '[ "$(val 2097152 MemoryMax)" = 1113M ]'
chk "2G high" '[ "$(val 2097152 MemoryHigh)" = 1001M ]'
chk "4G max"  '[ "$(val 4194304 MemoryMax)" = 2547M ]'
chk "4G high" '[ "$(val 4194304 MemoryHigh)" = 2292M ]'
chk "8G max"  '[ "$(val 8388608 MemoryMax)" = 5414M ]'
chk "8G high" '[ "$(val 8388608 MemoryHigh)" = 4872M ]'
chk "tiny host: floor 256M" '[ "$(val 524288 MemoryMax)" = 256M ]'
chk "APP_MAX_MB moves the cap" '[ "$(APP_MAX_MB=0 val 2097152 MemoryMax)" = 1433M ]'
chk "has [Slice] section" 'sh "$S" 4194304 | grep -qx "\[Slice\]"'
chk "bad input refused" '! sh "$S" abc 2>/dev/null'
chk "reads /proc/meminfo by default" 'sh "$S" | grep -q "^MemoryMax=[0-9]*M$"'
# lint: the worker start and the installer use the slice
chk "route-start default scope has --slice" 'grep -q -- "--slice=claude-workers.slice" "$R/tools/route-start"'
chk "installer renders the slice" 'grep -q "render-workers-slice.sh" "$R/modules/claude/continuous-work/install-continuous-work.sh"'
chk "installer undo removes it" 'grep -q "rm -f \"\$U/claude-workers.slice\"" "$R/modules/claude/continuous-work/install-continuous-work.sh"'
[ $fails = 0 ] && echo "all ok" || { echo "$fails failed"; exit 1; }
