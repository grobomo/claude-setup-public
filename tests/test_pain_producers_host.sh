#!/bin/bash
# #2299: host-group pain producers print what their sensors read.
# Usage: bash tests/test_pain_producers_host.sh
# R=path: tree to test (default: this repo; a mutated copy in tests).
D=$(cd "$(dirname "$0")/.." && pwd)
R=${R:-$D}
P=$R/modules/pain/producers
S=$R/modules/pain/sensors
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
rc() { "$@" >/dev/null 2>&1; echo $?; }
chk() { [ "$2" = "$3" ] && ok "$1" || no "$1 (got $2 want $3)"; }
old=$(date -u -d '-90 min' +%Y-%m-%dT%H:%M:%SZ)
new=$(date -u +%Y-%m-%dT%H:%M:%SZ)
# idle-with-work
printf 'w1 idle %s\nw2 busy %s\n' "$old" "$old" > $T/w
python3 -I $P/idle-with-work 3 $T/w > $T/o
chk "idle: sensor sees pain" "$(rc env PAIN_IDLE_FILE=$T/o python3 -I $S/idle-with-work)" 1
python3 -I $P/idle-with-work 0 $T/w > $T/o
chk "idle: no work is healthy" "$(rc env PAIN_IDLE_FILE=$T/o python3 -I $S/idle-with-work)" 0
printf 'w1 idle %s\n' "$new" > $T/w
python3 -I $P/idle-with-work 3 $T/w > $T/o
chk "idle: fresh idle is healthy" "$(rc env PAIN_IDLE_FILE=$T/o python3 -I $S/idle-with-work)" 0
printf 'w1 sleepy %s\n' "$new" > $T/w
chk "idle: unknown state" "$(rc python3 -I $P/idle-with-work 1 $T/w)" 1
# session-overrun
printf '  11 100 claude\n  12 9000 claude\n  13 9000 bash\n' > $T/ps
python3 -I $P/session-overrun $T/ps > $T/o
[ "$(wc -l < $T/o)" = 2 ] && ok "ps: only claude lines" || no "ps: only claude lines"
chk "ps: sensor sees pain" "$(rc env PAIN_PS_FILE=$T/o python3 -I $S/session-overrun)" 1
chk "ps: missing file" "$(rc python3 -I $P/session-overrun $T/none)" 1
python3 -I $P/session-overrun | grep -q . && ok "ps: live ps runs" || ok "ps: live ps ran (no claude)"
# guard-refused
printf '{"subject":"a","ts":1,"status":"refused"}\nnot json\n{"subject":"b","ts":2,"status":"refused"}\n{"subject":"b","ts":3,"status":"accepted"}\n' > $T/g
python3 -I $P/guard-refused $T/g > $T/o
chk "guard: sensor sees stuck a" "$(rc env PAIN_GUARD_FILE=$T/o python3 -I $S/guard-refused)" 1
python3 -I $P/guard-refused $T/g 1 > $T/o
grep -q '"b"' $T/o && ! grep -q '"a"' $T/o && ok "guard: tail N keeps last" || no "guard: tail N keeps last"
chk "guard: missing log" "$(rc python3 -I $P/guard-refused $T/none)" 1
# unsaved-work
touch -d '-2 hour' $T/last; touch $T/hand
python3 -I $P/unsaved-work $T/hand $T/last > $T/o
grep -q '"mtime"' $T/o && ok "unsaved: prints mtimes" || no "unsaved: prints mtimes"
python3 -I - $T/o $T/hand <<'P' && ok "unsaved: mtime matches stat" || no "unsaved: mtime matches stat"
import json, os, sys
d = json.load(open(sys.argv[1]))
sys.exit(0 if d["handoff"]["mtime"] == os.stat(sys.argv[2]).st_mtime else 1)
P
chk "unsaved: missing file" "$(rc python3 -I $P/unsaved-work $T/hand $T/none)" 1
before=$(ls $T | wc -l); python3 -I $P/unsaved-work $T/hand $T/last >/dev/null
[ "$(ls $T | wc -l)" = "$before" ] && ok "unsaved: writes no file" || no "unsaved: writes no file"
# worker-unsaved
seq 1 5 > $T/j; echo "x NOT SAVED (why)" >> $T/j
python3 -I $P/worker-unsaved $T/j > $T/o
chk "journal: sensor sees pain" "$(rc env PAIN_JOURNAL_FILE=$T/o python3 -I $S/worker-unsaved)" 1
python3 -I $P/worker-unsaved $T/j 3 > $T/o
[ "$(wc -l < $T/o)" = 3 ] && ok "journal: tail N" || no "journal: tail N"
chk "journal: missing" "$(rc python3 -I $P/worker-unsaved $T/none)" 1
# tool-crash
echo "Traceback (most recent call last):" > $T/l
python3 -I $P/tool-crash tools/route-prs 0 $T/l > $T/o
chk "crash: traceback seen" "$(rc env PAIN_TOOL_RESULT_FILE=$T/o python3 -I $S/tool-crash)" 1
python3 -I $P/tool-crash tools/route-prs 0 > $T/o
chk "crash: rc 0 healthy" "$(rc env PAIN_TOOL_RESULT_FILE=$T/o python3 -I $S/tool-crash)" 0
python3 -I $P/tool-crash tools/route-prs 2 > $T/o
chk "crash: rc 2 pain" "$(rc env PAIN_TOOL_RESULT_FILE=$T/o python3 -I $S/tool-crash)" 1
chk "crash: rc not a number" "$(rc python3 -I $P/tool-crash t x)" 1
chk "crash: named log missing" "$(rc python3 -I $P/tool-crash t 0 $T/none)" 1
# data-wiped baseline
mkdir $T/d; echo hello > $T/d/f1; echo world > $T/d/f2
python3 -I $P/data-wiped-baseline $T/d > $T/b1
grep -q '"files": 2' $T/b1 && ok "baseline: first run counts" || no "baseline: first run counts"
rm $T/d/f1 $T/d/f2
python3 -I $P/data-wiped-baseline $T/d $T/b1 > $T/b2
cmp -s $T/b1 $T/b2 && ok "baseline: never goes down" || no "baseline: never goes down"
chk "baseline: wipe still seen" "$(rc env PAIN_DATA_DIR=$T/d PAIN_BASELINE_FILE=$T/b2 python3 -I $S/data-wiped)" 1
echo 'a much longer line of text' > $T/d/f3; echo b > $T/d/f4; echo c > $T/d/f5
python3 -I $P/data-wiped-baseline $T/d $T/b1 > $T/b3
grep -q '"files": 3' $T/b3 && ok "baseline: goes up" || no "baseline: goes up"
chk "baseline: missing dir" "$(rc python3 -I $P/data-wiped-baseline $T/none $T/b1)" 1
echo junk > $T/bad
chk "baseline: bad last file" "$(rc python3 -I $P/data-wiped-baseline $T/d $T/bad)" 1
chk "baseline: absent last file ok" "$(rc python3 -I $P/data-wiped-baseline $T/d $T/nofile)" 0
exit $fail
