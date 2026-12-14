#!/bin/sh
# check-disk-and-memory.sh DISK_PCT MEM_PCT (#224): fail when / or
# $HOME is more than DISK_PCT % full, or RAM more than MEM_PCT % used
# (MemAvailable, /proc/meminfo; man 5 proc). First line = reason.
# Test hooks: MEMINFO (file), DF (command).
set -eu
disk=${1:-90}; mem=${2:-90}
msg=""
for d in / "$HOME"; do
  p=$(${DF:-df} -P "$d" | awk 'NR==2{sub("%","",$5); print $5}')
  [ "$p" -le "$disk" ] || msg="$msg disk $d ${p}%>${disk}%;"
done
m=$(awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2}
  END{if(t>0) printf "%d", 100-a*100/t; else print -1}' \
  "${MEMINFO:-/proc/meminfo}")
[ "$m" -ge 0 ] || { echo "cannot read memory"; exit 1; }
[ "$m" -le "$mem" ] || msg="$msg memory ${m}%>${mem}%;"
[ -z "$msg" ] || { echo "${msg# }"; exit 1; }
echo "disk and memory ok (memory ${m}%)"
