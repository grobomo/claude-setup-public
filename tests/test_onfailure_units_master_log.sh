#!/usr/bin/env bash
# OnFailure units write a level 1 jobs line to the master log (#2911).
# clock-failed is a root unit: it must not run master-log (#2928).
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
fail=0
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
# %h -> fake home whose claude-setup is this repo; no path
# rewrite, so a wrong unit path fails (#2928).
H="$T/fakehome"; mkdir -p "$H"; ln -s "$R" "$H/claude-setup"
c="$R/modules/clock/clock-failed.service"
if grep -q master-log "$c" || ! grep -q "root unit must not run" "$c"; then
  echo "FAIL clock-failed: must not run master-log (root unit)"; fail=1
else echo "PASS clock-failed has no master-log line"; fi
# shellcheck disable=SC2043 # one unit left; list kept for more
for pair in "modules/claude/weekly-report/weekly-report-failed.service weekly-report.service"; do
  # shellcheck disable=SC2086 # split on purpose
  set -- $pair; f="$R/$1"; unit=$2
  lg=$(grep -n '^ExecStart=/usr/bin/logger' "$f" | cut -d: -f1)
  ml=$(grep -n '^ExecStart=-%h/claude-setup/tools/master-log add jobs job.failed 1 ' "$f" | cut -d: -f1)
  if [ -z "$lg" ] || [ -z "$ml" ] || [ "$ml" -le "$lg" ]; then
    echo "FAIL $1: need logger line then '-' master-log line"; fail=1; continue
  fi
  cmd=$(sed -n "${ml}p" "$f" | sed 's/^ExecStart=-//; s#%h#'"$H"'#')
  d="$T/$unit"; mkdir -p "$d"
  MASTER_LOG_DIR="$d" MASTER_LOG_JOURNAL=0 eval "$cmd" || { echo "FAIL $1: command failed"; fail=1; continue; }
  n=$(wc -l < "$d/master.jsonl")
  ok=$(python3 -I -c 'import json,sys
r=[json.loads(l) for l in open(sys.argv[1])]
print(int(len(r)==1 and r[0]["part"]=="jobs" and r[0]["kind"]=="job.failed" and r[0]["level"]==1 and r[0]["subject"]==sys.argv[2]))' "$d/master.jsonl" "$unit")
  if [ "$n" = 1 ] && [ "$ok" = 1 ]; then echo "PASS $1"; else echo "FAIL $1: bad line"; cat "$d/master.jsonl"; fail=1; fi
done
exit $fail
