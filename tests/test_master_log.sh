#!/bin/bash
# shellcheck disable=SC2317,SC2086,SC2016,SC2034,SC2155,SC2010
# Test tools/master-log (#2892). Uses a throwaway dir, never the real log.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export MASTER_LOG_DIR=$T/d
unset MASTER_LOG_OFF MASTER_LOG_NOW MASTER_LOG_MAX_BYTES
ML=tools/master-log
L=$T/d/master.jsonl
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
chk() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
fresh() { rm -rf "$T/d"; }
pj() { python3 -I -c "import json,sys
for l in open(sys.argv[1]):
    d=json.loads(l); print($1)" "$L"; }

# 1 format and fp
fresh
export MASTER_LOG_NOW=1000000000
$ML add jobs job.failed 2 digest "it broke" "#12"
chk "one line" "[ $(wc -l <$L) = 1 ]"
chk "fields" "[ \"\$(pj \"','.join(sorted(d))\")\" = ev,fp,kind,level,msg,part,prev,seq,subject,ts ]"
want=$(printf 'jobs\0job.failed\0digest' | sha1sum | cut -c1-12)
chk "fp is sha1-12 of part+kind+subject" "[ \"\$(pj 'd[\"fp\"]')\" = $want ]"
chk "ts iso Z" "grep -q '\"ts\":\"2001-09-09T01:46:40Z\"' $L"
chk "mode 0600" "[ \$(stat -c %a $L) = 600 ]"
M=$(printf 'x%.0s' $(seq 300))
$ML add jobs long 1 s "$M"
chk "msg cut to 200" "[ \"\$(pj 'len(d[\"msg\"])' | tail -1)\" = 200 ]"

# 2 non-ASCII escaped
fresh
$ML add jobs k 1 s "caf$(printf '\303\251') ok"
chk "non-ASCII escaped" "grep -q 'caf\\\\u00e9' $L && ! grep -qP '[^\\x00-\\x7f]' $L"

# 3 concurrent writers
fresh
unset MASTER_LOG_NOW
for i in $(seq 20); do $ML add jobs k 1 "s$i" "m$i" & done
wait
chk "20 whole lines" "[ $(wc -l <$L) = 20 ]"
chk "unique increasing seq" "[ \"\$(pj 'd[\"seq\"]' | tr '\n' ' ')\" = \"$(seq -s ' ' 20) \" ]"
chk "no spool left" "[ ! -s $T/d/spool.jsonl ]"

# 4 lock timeout -> spool -> drained
fresh
$ML add jobs k 1 first x
( flock -x 9; sleep 3 ) 9>"$T/d/master.lock" &
sleep 0.5
MASTER_LOG_LOCK_TIMEOUT=0.3 $ML add jobs k 1 spooled x
chk "spooled when locked" "[ -s $T/d/spool.jsonl ] && [ $(wc -l <$L) = 1 ]"
wait
$ML add jobs k 1 third x
chk "drained by next writer" "[ $(wc -l <$L) = 3 ] && [ ! -e $T/d/spool.jsonl ]"
chk "seq 1..3 after drain" "[ \"\$(pj 'd[\"seq\"]' | tr '\n' ' ')\" = '1 2 3 ' ]"

# 5 rotation, gzip, cap
fresh
export MASTER_LOG_MAX_BYTES=300
export MASTER_LOG_NOW=$(date +%s)
for i in $(seq 40); do $ML add jobs k 1 "s$i" "$(printf 'y%.0s' $(seq 80))"; done
n=$(ls $T/d | grep -c '^master.jsonl\.[0-9]')
chk "rotated copies exist" "[ $n -ge 3 ]"
chk "copy .1 plain" "[ -f $T/d/master.jsonl.1 ]"
chk "copy .2 gzipped" "[ -f $T/d/master.jsonl.2.gz ] && [ ! -e $T/d/master.jsonl.2 ]"
chk "gz is readable" "zcat $T/d/master.jsonl.2.gz | head -1 | grep -q '^{'"
for i in $(seq 200); do $ML add jobs k 1 "t$i" "$(printf 'y%.0s' $(seq 80))"; done
n=$(ls $T/d | grep -c '^master.jsonl\.[0-9]')
chk "young copies are never cut by the cap (>10 kept)" "[ $n -gt 10 ]"

# 6 age retention and 7-day floor
mk() { # mk AGE_DAYS... : copies .1 (plain), .2.. (gz) of given ages
  local i=0 age f
  for age in "$@"; do
    i=$((i+1))
    f=$D/master.jsonl.$i; [ $i = 1 ] || f=$f.gz
    echo '{}' >$f; touch -d "@$((NOW - age*86400))" $f
  done
}
NOW=$(date +%s); export MASTER_LOG_NOW=$NOW
fresh; D=$T/d
$ML add jobs k 1 s x
mk 1 3 40 5
MASTER_LOG_MAX_BYTES=1 $ML add jobs k 1 s2 x
chk "30-day-old copy deleted (age rule)" "[ \$(find $D -name 'master.jsonl.*' -mtime +30 | wc -l) = 0 ] && [ \$(ls $D | grep -c '^master.jsonl\.[0-9]') = 4 ]"
fresh
$ML add jobs k 1 s x
mk 1 1 1 1 1 1 1 1 1 1 1 1
MASTER_LOG_MAX_BYTES=1 $ML add jobs k 1 s2 x
chk "7-day floor: 13 young copies all kept" "[ \$(ls $D | grep -c '^master.jsonl\.[0-9]') = 13 ]"
fresh
$ML add jobs k 1 s x
mk 1 1 1 1 1 1 1 1 1 1 10 10
MASTER_LOG_MAX_BYTES=1 $ML add jobs k 1 s2 x
chk "cap deletes copies older than 7 days" "[ \$(ls $D | grep -c '^master.jsonl\.[0-9]') = 11 ]"

# 7 repeat collapsing
fresh
unset MASTER_LOG_MAX_BYTES
export MASTER_LOG_NOW=2000000000
for i in 1 2 3 4; do $ML add jobs k 2 same x; done
chk "repeats within 10 min not written" "[ $(wc -l <$L) = 1 ]"
export MASTER_LOG_NOW=$((2000000000 + 700))
$ML add jobs k 2 other x
chk "repeat line with count after window" "grep -q '\"kind\":\"repeat\".*\"count\":3' $L"
$ML add jobs k 2 same x
chk "same fp after window is written again" "[ \$(grep -c '\"subject\":\"same\"' $L) = 3 ]"

# 8 level 0 dropped
fresh
$ML add jobs k 0 s x
chk "level 0 dropped" "[ ! -s $L ]"
$ML add jobs k 7 s x 2>/dev/null; rc=$?
chk "bad level refused" "[ $rc = 2 ]"

# 9 kill switch: logs, but reports no action
fresh
a=$(python3 -I -c "
import importlib.machinery as m, importlib.util as u
l=m.SourceFileLoader('ml','tools/master-log'); s=u.spec_from_loader('ml',l); x=u.module_from_spec(s); l.exec_module(x)
print(x.add('p','k',3,'a','m')['act'])
")
b=$(MASTER_LOG_OFF=1 python3 -I -c "
import importlib.machinery as m, importlib.util as u
l=m.SourceFileLoader('ml','tools/master-log'); s=u.spec_from_loader('ml',l); x=u.module_from_spec(s); l.exec_module(x)
print(x.add('p','k',3,'b','m')['act'])
")
chk "importable; act true by default" "[ $a = True ]"
chk "kill switch: act false" "[ $b = False ]"
chk "kill switch still logs" "[ $(wc -l <$L) = 2 ]"

[ $fail = 0 ] && echo "ALL PASS"
exit $fail
