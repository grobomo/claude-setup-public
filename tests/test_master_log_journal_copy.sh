#!/bin/bash
# shellcheck disable=SC2317,SC2086,SC2016,SC2034,SC2155,SC2010
# Test the journal copy of tools/master-log (#2901). Stub logger only.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export MASTER_LOG_DIR=$T/d
unset MASTER_LOG_OFF MASTER_LOG_NOW MASTER_LOG_JOURNAL
ML=$PWD/tools/master-log
B=$T/bin; mkdir "$B"
C=$T/calls
printf '#!/bin/bash\necho "$*" >> %s\n' "$C" > "$B/logger"
chmod +x "$B/logger"
BASE=/usr/bin:/bin
fail=0
chk() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fail=1; fi; }
fresh() { rm -rf "$T/d" "$C"; touch "$C"; }
P=$B:$BASE

fresh
PATH=$P $ML add jobs job.failed 2 s1 "boom"
chk "level 2 calls logger once" "[ \$(wc -l <$C) = 1 ]"
chk "tag master-log" "grep -q '^-t master-log ' $C"
chk "same json as the file" "grep -qF \"\$(cat $T/d/master.jsonl)\" $C"
fresh
PATH=$P $ML add jobs job.failed 1 s2 "meh"
chk "level 1 no call" "[ ! -s $C ]"
chk "level 1 still written" "[ \$(wc -l <$T/d/master.jsonl) = 1 ]"
fresh
PATH=$P MASTER_LOG_JOURNAL=0 $ML add jobs job.failed 3 s3 "off"
chk "JOURNAL=0 no call" "[ ! -s $C ]"
fresh
NB=$T/nobin; mkdir "$NB"
ln -s "$(command -v python3)" "$NB/python3"
PATH=$NB command -v logger >/dev/null && { echo "FAIL: logger on PATH"; fail=1; }
PATH=$NB $ML add jobs job.failed 2 s4 "nologger"; rc=$?
chk "no logger: exit 0" "[ $rc = 0 ]"
chk "no logger: line written" "[ \$(wc -l <$T/d/master.jsonl) = 1 ]"
fresh
printf '#!/bin/bash\nexit 1\n' > "$B/logger"
PATH=$P $ML add jobs job.failed 2 s5 "failing"; rc=$?
chk "failing logger: exit 0" "[ $rc = 0 ]"
chk "failing logger: line written" "[ \$(wc -l <$T/d/master.jsonl) = 1 ]"
exit $fail
