#!/bin/sh
# check-cpu-load.sh MAX_PER_CPU (#224): fail when the 15-minute load
# average (/proc/loadavg, man 5 proc) is above MAX_PER_CPU per CPU.
# 15 min, not 1 min: a short build spike is normal, not an alarm.
# Test hooks: LOADAVG (file), NPROC (number).
set -eu
max=${1:-2}
n=${NPROC:-$(nproc)}
read -r _ _ l15 _ < "${LOADAVG:-/proc/loadavg}"
if awk -v l="$l15" -v n="$n" -v m="$max" 'BEGIN{exit !(l > n*m)}'
then echo "load $l15 over $max per CPU ($n CPUs)"; exit 1; fi
echo "load $l15 ok ($n CPUs)"
