#!/bin/sh
# check-cpu-load.sh MAX_PER_CPU (#224): fail when the 15-minute load
# average (/proc/loadavg, man 5 proc) is above MAX_PER_CPU per CPU.
# 15 min, not 1 min: a short build spike is normal, not an alarm.
# Also appends one CSV row per run (#735): time, load1/5/15, CPUs,
# Claude sessions, test runs, psi_some300 (#735: PSI cpu "some"
# avg300 from /proc/pressure/cpu, empty when missing). Rows over 30 days old are dropped (#793). Data for a decision on the limit; a log
# failure never changes the check result. No row if loadavg is unread.
# Test hooks: LOADAVG (file), NPROC (number), PS_CMD (prints
# "comm args" lines like ps -eo comm=,args=), LOAD_CSV (file),
# PSI_CPU (file).
set -eu
max=${1:-2}
n=${NPROC:-$(nproc)}
read -r l1 l5 l15 _ < "${LOADAVG:-/proc/loadavg}"
log_load() {
  f=${LOAD_CSV:-$HOME/.local/state/claude-setup/health-checks/cpu-load.csv}
  mkdir -p "$(dirname "$f")"
  hdr="time,load1,load5,load15,cpus,claude,tests,psi_some300"
  [ -s "$f" ] || echo "$hdr" > "$f"
  # claude = processes whose command is claude (not its bundled
  # tools, which also report comm claude); tests = running
  # run-local-tests (script is arg 1 or 2; shell wrappers that only
  # mention the name in a long command line do not count).
  counts=$(${PS_CMD:-ps -eo comm=,args=} | awk '
    { a = $2; sub(/.*\//, "", a) }
    a == "claude" { c++ }
    $2 ~ /(^|\/)run-local-tests$/ || $3 ~ /(^|\/)run-local-tests$/ { t++ }
    END { print c + 0 "," t + 0 }')
  psi=$(awk '$1 == "some" { for (i = 2; i <= NF; i++)
    if ($i ~ /^avg300=[0-9.]+$/) { sub(/avg300=/, "", $i); print $i } }' \
    "${PSI_CPU:-/proc/pressure/cpu}" 2>/dev/null) || psi=
  echo "$(date -u +%Y-%m-%dT%H:%M:%SZ),$l1,$l5,$l15,$n,$counts,$psi" >> "$f"
  # Cap (#793): keep 30 days. UTC ISO times sort as text, so a string
  # compare with the cutoff works. Temp file + rename = atomic.
  # Line 1 becomes the new header (old files had 7 columns).
  cut=$(date -u -d '30 days ago' +%Y-%m-%dT%H:%M:%SZ)
  tmp=$(mktemp "$f.XXXXXX")
  if awk -F, -v c="$cut" -v h="$hdr" 'NR == 1 { print h; next } $1 >= c' "$f" > "$tmp"
  then mv "$tmp" "$f"; else rm -f "$tmp"; fi
}
case "$l1$l5$l15" in *[!0-9.]*|"") ;; *) log_load 2>/dev/null || true ;; esac
if awk -v l="$l15" -v n="$n" -v m="$max" 'BEGIN{exit !(l > n*m)}'
then echo "load $l15 over $max per CPU ($n CPUs)"; exit 1; fi
echo "load $l15 ok ($n CPUs)"
