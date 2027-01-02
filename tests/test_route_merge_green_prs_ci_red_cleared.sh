#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck disable=SC2016,SC2034,SC2154  # checks are eval strings
# #5208: our own "CI red at commit SHA7" send-back is answered when the
# head is unchanged and the newest run of each named check is success
# (a body-only fix turns lint green with no push). Manual markers and
# moved heads keep the old rule.
# shellcheck source=lib/merge-green-setup.sh
. "$(dirname "$0")/lib/merge-green-setup.sh"
export SWEEP_NO_RECHECK_S=0
# rp ASK: route-prs says PR 12 was sent back with this ask
rp() { RP_JSON=$(python3 -I -c 'import json,sys;print(json.dumps([{"number":12,"changes":True,"ask":sys.argv[1]}]))' "$1"); export RP_JSON; }
# roll NAME CONCL [STARTED]: the list rollup has one named run
roll() { python3 -I -c '
import json,sys
p=sys.argv[1];d=json.load(open(p))
d[0]["statusCheckRollup"]=[{"__typename":"CheckRun","name":sys.argv[2],"status":"COMPLETED","conclusion":sys.argv[3],"startedAt":sys.argv[4]}]
json.dump(d,open(p,"w"))' "$T/list.json" "$@"; }
ASK="Merge sweep: CI red at commit ${H:0:7}: lint=fail. Sent back to the worker: fix and push."
waiting='waiting for a fix push'
reset; rp "$ASK"; roll lint SUCCESS 2030-01-01T00:00:02Z; go
t "(a) same head, named check green: merged" 'merged'
t "(a) logs the clear" 'grep -q "CI-red send-back answered" <<<"$out"'
reset; rp "$ASK"; roll lint FAILURE 2030-01-01T00:00:02Z; go
t "(b) check still red: waits" '! merged && grep -q "$waiting" <<<"$out"'
reset; rp "$ASK"; roll tests SUCCESS 2030-01-01T00:00:02Z; go
t "(c) named check has no run: waits" '! merged && grep -q "$waiting" <<<"$out"'
reset; rp "Manager: fix the docs
<!-- manager: changes -->"; roll lint SUCCESS 2030-01-01T00:00:02Z; go
t "(d) manual marker: waits" '! merged && grep -q "$waiting" <<<"$out"'
reset; rp "Merge sweep: CI red at commit abcdef0: lint=fail. Sent back to the worker: fix and push."; roll lint SUCCESS 2030-01-01T00:00:02Z; go
t "(e) head moved: old rule, waits" '! merged && grep -q "$waiting" <<<"$out"'
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
