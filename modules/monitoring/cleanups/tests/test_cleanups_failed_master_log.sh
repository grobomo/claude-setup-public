#!/usr/bin/env bash
# cleanups-failed.service also writes a level 1 jobs line (#2918).
set -u
R=$(cd "$(dirname "$0")/../../../.." && pwd)
f="$R/modules/monitoring/cleanups/cleanups-failed.service"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
# %h -> fake home whose claude-setup is this repo; no path
# rewrite, so a wrong unit path fails (#2928).
H="$T/fakehome"; mkdir -p "$H"; ln -s "$R" "$H/claude-setup"
lg=$(grep -n '^ExecStart=/bin/sh -c .logger' "$f" | cut -d: -f1)
ml=$(grep -n '^ExecStart=-%h/claude-setup/tools/master-log add jobs job.failed 1 cleanups.service ' "$f" | cut -d: -f1)
if [ -z "$lg" ] || [ -z "$ml" ] || [ "$ml" -le "$lg" ]; then
  echo "FAIL: need logger line then '-' master-log line"; exit 1
fi
cmd=$(sed -n "${ml}p" "$f" | sed 's/^ExecStart=-//; s#%h#'"$H"'#')
mkdir -p "$T/home"
HOME="$T/home" XDG_STATE_HOME="$T/state" MASTER_LOG_JOURNAL=0 eval "$cmd" || { echo "FAIL: command failed"; exit 1; }
log="$T/state/claude-setup/master-log/master.jsonl"
ok=$(python3 -I -c 'import json,sys
r=[json.loads(l) for l in open(sys.argv[1])]
print(int(len(r)==1 and r[0]["part"]=="jobs" and r[0]["kind"]=="job.failed" and r[0]["level"]==1 and r[0]["subject"]=="cleanups.service"))' "$log" 2>&1)
[ "$ok" = 1 ] && { echo "PASS cleanups-failed master-log line"; exit 0; }
echo "FAIL: bad line"; cat "$log"; exit 1
