#!/usr/bin/env bash
# restore-preflight-failed writes a level 1 jobs line (#2919).
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
F=${1:-$R/modules/restore/units/restore-preflight-failed.service}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
# %h -> fake home whose claude-setup is this repo; no path
# rewrite, so a wrong unit path fails (#2928).
H="$T/fakehome"; mkdir -p "$H"; ln -s "$R" "$H/claude-setup"
fail() { echo "FAIL: $*"; exit 1; }
ml=$(grep -n '^ExecStartPre=-%h/claude-setup/tools/master-log add jobs job.failed 1 restore-preflight.service ' "$F" | cut -d: -f1)
[ -n "$ml" ] || fail "no master-log ExecStartPre"
[ "$(grep -c '^ExecStart=' "$F")" = 1 ] || fail "need exactly one ExecStart"
tail -n 1 "$F" | grep -q '^ExecStart=.*alert-preflight-failed$' || fail "unit must end with the alert ExecStart"
cmd=$(sed -n "${ml}p" "$F" | sed 's/^ExecStartPre=-//; s#%h#'"$H"'#')
mkdir -p "$T/h" "$T/s"
HOME=$T/h XDG_STATE_HOME=$T/s MASTER_LOG_JOURNAL=0 eval "$cmd" || fail "command failed"
python3 -I -c 'import json,sys
r=[json.loads(l) for l in open(sys.argv[1])]
print(int(len(r)==1 and r[0]["part"]=="jobs" and r[0]["kind"]=="job.failed" and r[0]["level"]==1 and r[0]["subject"]=="restore-preflight.service"))' "$T/s/claude-setup/master-log/master.jsonl" | grep -qx 1 || fail "bad log line"
echo "PASS restore-preflight-failed master log"
