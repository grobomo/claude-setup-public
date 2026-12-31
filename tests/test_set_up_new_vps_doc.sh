#!/usr/bin/env bash
# #3736: set-up-new-vps guide checks (part for Claude on the VPS).
# Usage: bash tests/test_set_up_new_vps_doc.sh [GUIDE]
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
G=${1:-$D/wiki/howto/set-up-new-vps.md}
f=0
bad() { echo "FAIL $1"; f=1; }
grep -q '^## 5\. Claude on the VPS itself' "$G" || bad "no on-VPS part"
grep -qi 'skip steps 1 and 2' "$G" || bad "does not skip steps 1 and 2"
grep -qF 'keys/NAME.pub' "$G" || bad "no keys/NAME.pub mention"
grep -qi 'root login' "$G" || bad "no root login mention"
# the part: each ### step has a Check: and an Undo: line
part=$(awk '/^## 5\./{p=1;next} /^## /{p=0} p' "$G")
echo "$part" | awk 'function chk(){if(s&&!(c&&u))print "FAIL step lacks Check/Undo: " s}
  /^### /{chk(); s=$0;c=u=0} /^Check:/{c=1} /^Undo:/{u=1} END{chk()}' \
  | grep . && f=1
n=$(echo "$part" | grep -c '^### ')
[ "$n" -ge 4 ] || bad "fewer than 4 steps in the part"
# pinned fetch, never main
echo "$part" | grep -q '/main\b' && bad "part fetches main"
echo "$part" | grep -qE '^    V=' || bad "no pinned V="
# dry run comes before the real run
a=$(grep -n -F -- 'site.yml $S --check --diff' "$G" | tail -1 | cut -d: -f1)
b=$(grep -n '^    \$A site.yml \$S \$K' "$G" | tail -1 | cut -d: -f1)
[ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ] || bad "dry run not before real run"
# #4221: no deploy account on the customer's own VPS
echo "$part" | grep -qF "S='--skip-tags deploy_user'" || bad "no deploy_user skip"
echo "$part" | grep -q 'inventory.local.example.yml' || bad "5b not the local inventory"
echo "$part" | grep -qE '^    \$A site.yml \$S --check' || bad "5c lacks \$S"
# #1199 practice run: 5b installs rhel-system-roles too (the roles
# journald, auditd, firewall need it), and the Undo removes it
echo "$part" | grep -qE "^    R='ansible-core rhel-system-roles'$" || bad "5b R= lacks rhel-system-roles"
echo "$part" | grep -qF 'sudo dnf -y install $R' || bad "5b does not install \$R"
echo "$part" | grep -qF 'sudo dnf -y remove $R' || bad "5b Undo does not remove \$R"
# #1199 practice run: 5b fills in the login by command, not by hand
echo "$part" | grep -qF 'sed -i "s/\bUSER\b/$(id -un)/" $F' || bad "5b no sed for USER"
echo "$part" | grep -qF 'grep -cw USER ~/.config/claude-setup/vps-inventory.yml' || bad "5b Check lacks USER word count"
echo "$part" | grep -qF 'grep user: ~/.config/claude-setup/vps-inventory.yml' || bad "5b Check lacks user: grep"
echo "$part" | grep -qF 'USER$' && bad "5b Check still anchors USER to line end"
# #4268: 5d names the trial, the second login and the status box
echo "$part" | grep -qi 'trial' || bad "5d no trial"
echo "$part" | grep -qi 'log in again' || bad "5d no second login"
echo "$part" | grep -qF 'sudo sh $F status' || bad "5d no status box"
echo "$part" | grep -qF 'trial: running, key login seen' || bad "5d no status result"
# #4290: a box with sudo or ansible-playbook is a customer box:
# the paragraph just before it carries the marker, and each
# playbook box has --ask-become-pass and a log under ~/vb
echo "$part" | awk '
  function end_box(){ if(inb){ if(need&&!mark) print "FAIL box lacks [customer box] marker: " first
      if(pb&&!ask) print "FAIL playbook box lacks --ask-become-pass: " first
      if(pb&&!lg) print "FAIL playbook box lacks tee to ~/vb: " first }
    inb=0 }
  /^    / { if(!inb){inb=1; first=$0; need=pb=ask=lg=0; mark=(prev ~ /\[customer box\]/ || pp ~ /\[customer box\]/)}
    if($0 ~ /sudo |ansible-playbook|\$A site/) need=1
    if($0 ~ /\$A site/) pb=1
    if($0 ~ /--ask-become-pass/) ask=1
    if($0 ~ /tee ~\/vb\//) lg=1
    next }
  /^$/ { next }
  { end_box(); pp=prev; prev=$0 }
  END{ end_box() }' | grep . && f=1
# #4312: a box can change folder, so the restart is `cd` then
# `claude -c`; join wrapped lines, then each sentence naming
# claude -c must name cd before it
echo "$part" | tr '\n' ' ' | grep -o '[^.;]*claude -c[^.;]*' \
  | grep -v 'cd`*,* *then[^`]*`*claude -c' | grep . \
  && bad "claude -c without cd before it"
# #4628: no line of a customer box ends in a backslash (a pasted
# trailing space breaks it); a pipe at the line end continues it
echo "$part" | grep -E '^    ' | grep -q '\\$' \
  && bad "customer box line ends in a backslash"
# every command line (4-space indent) fits 38 columns
awk '/^    [^ ]/ && length>38 {print "line " NR ": " $0; e=1} END{exit e}' "$G" \
  || bad "command line over 38 columns"
[ $f = 0 ] && echo "ok"
exit $f
