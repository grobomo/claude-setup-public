#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4301 (assign-of-1199): quickstart step 10 must show the scan as failing-rule
# counts, in the shape of the Report task msg of the vps_cis_baseline role, and
# must not call the number a score.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${1:-$D/wiki/howto/customer-quickstart.md}
G=${3:-$D/wiki/howto/set-up-new-vps.md}
T=${2:-$D/modules/vps-builder/roles/vps_cis_baseline/tasks/main.yml}
f=0
bad() { echo "FAIL $1"; f=1; }
# Build the line shape from the msg of the Report task (sample counts 7 and 2).
msg=$(awk '/- name: Report/{k=1} k && /msg:/{print; exit}' "$T")
[ -n "$msg" ] || bad "no msg in the Report task"
line=$(printf '%s\n' "$msg" | sed -e 's/^[^"]*"//' -e 's/"[^"]*$//' \
  -e 's/{{ cis_before[^}]*}}/7/' -e 's/{{ cis_after.stdout_lines | length }}/2/' \
  -e 's/ *{{[^}]*}}//g')
case $line in "before: 7 failing; after: 2 failing") ;; *) bad "unexpected line shape from the role: $line" ;; esac
s=$(awk '/^### Step 10:/{k=1;next} /^### /{k=0} k' "$Q")
[ -n "$s" ] || bad "no step 10"
case $s in *"$line"*) ;; *) bad "step 10 has no line of the shape: $line" ;; esac
printf '%s\n' "$s" | grep -qi 'scan score\|higher is safer\|the score' && bad "step 10 still calls the number a score"
printf '%s\n' "$s" | grep -qi 'fewer failing rules is safer' || bad "step 10 does not say fewer failing rules is safer"
printf '%s\n' "$s" | grep -qi 'after count.*before count' || bad "step 10 stop rule is not in before/after counts"
# #4358: part 5 of the guide (Claude on the VPS) shows the same line and says when to stop.
p=$(awk '/^## 5\./{k=1;next} /^## /{k=0} k' "$G")
[ -n "$p" ] || bad "no part 5 in the guide"
case $p in *"$line"*) ;; *) bad "part 5 has no line of the shape: $line" ;; esac
printf '%s\n' "$p" | grep -q 'real-run.log' || bad "part 5 does not name real-run.log"
j=$(printf '%s' "$p" | tr '\n' ' ' | tr -s ' ')
case $j in *"after count is higher than the before count"*"stop"*"ask for help"*) ;; *) bad "part 5 stop rule (after count higher than before count, stop, ask for help) is missing" ;; esac
[ $f = 0 ] && echo "ok quickstart step 10 shows the scan as failing-rule counts"
