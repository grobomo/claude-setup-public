#!/usr/bin/env bash
# #1203: customer quickstart + terms page checks.
# Usage: bash tests/test_customer_docs.sh [QUICKSTART TERMS]
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${1:-$D/wiki/howto/customer-quickstart.md}
T=${2:-$D/wiki/legal/terms-and-risks.md}
f=0
bad() { echo "FAIL $1"; f=1; }
# every command block line fits 38 columns
awk '/^```/{b=!b;next} b&&length>38{print "line " NR ": " $0; e=1} END{exit e}' "$Q" \
  || bad "code line over 38 columns"
# each step has Does, You should see, If you see ... instead, Undo (#1313)
n=$(grep -c '^### Step' "$Q")
[ "$n" -gt 0 ] || bad "no steps"
awk 'function chk(){if(s&&!(d&&c&&x&&u))print "FAIL step lacks Does/You should see/If you see/Undo: " s}
  /^### Step/{chk(); s=$0;d=c=x=u=0}
  /^## /{chk(); s=""}
  /^Does:/{d=1} /^You should see:/{c=1} /^If you see .* instead:/{x=1} /^Undo:/{u=1}
  END{chk()}' "$Q" | grep . && f=1
# step 1 names both phone apps and the F-Droid fallback (#1313)
for w in 'iSH' 'Termux' 'F-Droid' 'apk add openssh-client' 'pkg install openssh'; do
  grep -qF -- "$w" "$Q" || bad "missing: $w"
done
# one paste-or-type rule, OWNER explained (#1313)
grep -qF 'Always paste.' "$Q" || bad "no always-paste rule"
grep -qF 'the OWNER edit in step 10' "$Q" || bad "rule does not name the OWNER edit"
grep -qF 'names the GitHub owner' "$Q" || bad "OWNER not explained"
# #1735: sources are plain links
for w in wiki.termux.com/wiki/Remote_Access wiki.alpinelinux.org/wiki/Alpine_Package_Keeper github.com/termux/termux-app#installation; do
  grep -qF -- "https://$w" "$Q" || bad "source link missing: $w"
done
# no placeholder the reader must invent (#1313)
grep -nE 'USER@SERVER|<[A-Z_]+>' "$Q" && bad "placeholder left"
# #1318: the guide step fetches a pinned URL (never main), saves
# it to a path, and the claude line uses that same path.
g=$(grep -n 'curl.*set-up-new-vps' "$Q" | head -1)
[ -n "$g" ] || bad "no step fetches set-up-new-vps"
blk=$(awk '/^```/{b=!b;next} b' "$Q")
echo "$blk" | grep -q '/main/' && bad "guide URL uses /main/"
echo "$blk" | grep -q '^V=\$V1\$V2$\|^V=[0-9a-f]\{7,\}\|^V=v[0-9]' || bad "guide URL not pinned (V=)"
out=$(echo "$blk" | sed -n 's/^curl .* -o \(.*set-up-new-vps.md\)$/\1/p' | head -1)
[ -n "$out" ] && echo "$blk" | grep -qF "claude \"follow $out \$P\"" \
  || bad "claude line path does not match curl -o path"
# #3767: step 6 has a cat box and the ssh-ed25519 line for a provider key field
echo "$blk" | grep -qx 'cat ~/.ssh/vps.pub' || bad "step 6: no cat ~/.ssh/vps.pub box"
grep -q 'starts with `ssh-ed25519`' "$Q" || bad "step 6: no ssh-ed25519 line"
grep -q 'provider has a field for your public key.*ask for help' "$Q" && bad "step 6: key field still says ask for help"
# #3794: Checklist names AlmaLinux 10; step 7 has the os-release box with its two lines
awk '/^## /{c=($0=="## Checklist");next} c' "$Q" | grep -qF 'AlmaLinux 10' || bad "Checklist: no AlmaLinux 10 line"
s7=$(awk '/^### /{k=($0 ~ /^### Step 7:/);next} /^## /{k=0} k' "$Q")
echo "$s7" | grep -qx 'grep PRETTY_NAME /etc/os-release' || bad "step 7: no os-release box"
echo "$s7" | grep -q '^You should see after the second box: .*AlmaLinux 10' || bad "step 7: no AlmaLinux 10 should-see line"
echo "$s7" | grep -q '^If you see another system name instead of AlmaLinux 10: stop and ask for help.*before step 8' || bad "step 7: no stop-before-step-8 line"
grep -q '^## Uninstall' "$Q" || bad "no uninstall"
# #3774: Uninstall has boxes for ~/vb and ~/.config/claude-setup above the "Then type" line
un=$(awk '/^## /{u=($0=="## Uninstall");next} u' "$Q")
pre=$(echo "$un" | awk '/^Then type `exit`/{exit} 1')
# shellcheck disable=SC2088  # literal ~ is the text in the guide
for p in '~/vb' '~/.config/claude-setup'; do
  echo "$pre" | grep -qx "rm -rf $p" || bad "uninstall: no box rm -rf $p above Then type"
  echo "$un" | grep '^Does: ' | grep -qF "\`$p\`" || bad "uninstall Does: line lacks $p"
done
# #3844: Uninstall removes the key line from the VPS and the VPS host key from the phone
echo "$un" | grep -q '^\$R "sed -i .*\$K.*\$F"$' || bad "uninstall: no box removing the vps.pub key from authorized_keys"
echo "$un" | grep -q '^F=\.ssh/authorized_keys$' || bad "uninstall: no F=.ssh/authorized_keys box"
echo "$un" | grep -qx 'ssh-keygen -R \${S#\*@}' || bad "uninstall: no ssh-keygen -R box for the VPS address"
echo "$un" | grep '^Does: ' | grep -q 'authorized_keys' || bad "uninstall Does: lacks authorized_keys"
echo "$un" | grep '^Does: ' | grep -q 'known_hosts' || bad "uninstall Does: lacks known_hosts"
# #1199: Uninstall says step 10 hardening stays and how to get back in
echo "$un" | grep '^Stays: ' | grep -q 'step 10' || bad "uninstall: no Stays: line naming step 10"
echo "$un" | grep '^Stays: ' | grep -q 'key-only' || bad "uninstall Stays: lacks key-only login"
echo "$un" | grep '^Stays: ' | grep -q 'ask for help' || bad "uninstall Stays: lacks the way back in"
# #4239: Step 7b makes the customer's own wheel login, with its boxes and its four lines
s7b=$(awk '/^### /{k=($0 ~ /^### Step 7b:/);next} /^## /{k=0} k' "$Q")
echo "$s7b" | grep -qx 'useradd -m -G wheel \$N' || bad "step 7b: no useradd -m -G wheel box"
echo "$s7b" | grep -qx 'passwd \$N' || bad "step 7b: no passwd box"
echo "$s7b" | grep -qx 'install -m 600 -o \$N -g \$N \$K \$D/' || bad "step 7b: no authorized_keys copy box"
echo "$s7b" | grep -qx 'N=LOGIN' || bad "step 7b: no N=LOGIN box"
[ "$(echo "$s7b" | grep -c 'ci-skip: .*tools/run-quickstart-ssh-steps')" = "$(echo "$s7b" | grep -c '^```$' | awk '{print $1/2}')" ] || bad "step 7b: a box lacks a ci-skip line naming tools/run-quickstart-ssh-steps"
grep -qF 'the LOGIN edit in step 7b' "$Q" || bad "typed-values rule does not name the LOGIN edit"
grep -q '^### Step 8:' "$Q" || bad "step 8 renumbered"
# #4239: steps 8 and 9 run as the new login in its home, so no box there may need root; step 10 has the customer box routine (#4311)
s89=$(awk '/^### /{k=($0 ~ /^### Step (8|9):/);next} /^## /{k=0} k' "$Q")
echo "$s89" | grep -qE '^(dnf|systemctl|sshd|useradd|chown|tee|cp|mv) |/etc/|/usr/' && bad "steps 8 or 9: a box needs root and has no sudo"
s10=$(awk '/^### /{k=($0 ~ /^### Step 10:/);next} /^## /{k=0} k' "$Q")
echo "$s10" | grep -qF '[customer box]' || bad "step 10 lacks the [customer box] routine"
echo "$s10" | grep -qF '/exit' || bad "step 10 routine lacks /exit"
echo "$s10" | grep -qF 'claude -c' || bad "step 10 routine lacks claude -c"
echo "$s10" | grep -qF 'never into Claude' || bad "step 10 lacks: the 7b password never goes into Claude"
echo "$s10" | grep -qiE 'claude (may )?asks? for the password|runs those with `sudo`' && bad "step 10 has Claude ask for the step 7b password"
grep -qF 'the `/exit`, `cd`, `claude -c` and `done`' "$Q" || bad "typed-values rule lacks the customer box words"
echo "$un" | grep -q '^\$R "sudo sed -i .*/root/\$F"$' || bad "uninstall: no box removing the key line of root"
echo "$un" | grep '^Stays: ' | grep -q 'step 7b' || bad "uninstall Stays: does not name the login from step 7b"
echo "$un" | grep '^Stays: ' | grep -qF "root's \`.ssh\` folder" || bad "uninstall Stays: does not name root's .ssh folder"
grep -q '^Undo: not needed: .*Uninstall part' "$Q" || bad "step 6 Undo does not point to Uninstall"
grep -q '^Draft. Not legal advice. Needs review by a lawyer before use with real customers.$' "$T" || bad "draft header"
grep -q '^Version: ' "$T" || bad "version line"
grep -qx 'Version: v2 (draft)' "$T" || bad "version not v2 (draft)"
# #3596: a "What we keep" part, one line per kind of data
grep -qx '## What we keep' "$T" || bad "no What we keep part"
keep=$(awk '/^## /{k=($0=="## What we keep");next} k' "$T")
for w in 'Setup issue' 'Acceptance record' 'Action log' 'Page-text files' 'Server IPs'; do
  echo "$keep" | grep -q "^- \*\*$w\*\*: .*kept" || bad "What we keep: no line for $w"
done
for w in 'Action log' 'Page-text files'; do
  echo "$keep" | grep "^- \*\*$w\*\*" | grep -q 'retention_days' || bad "What we keep: $w lacks retention_days"
done
# #4652: What we keep says no screenshot (no image is kept); step 10 names the linger task
echo "$keep" | grep -qi 'screenshot' && bad "What we keep says screenshot"
root10=$(awk '/^## /{k=($0=="## What step 10 changes as root");next} k' "$T")
echo "$root10" | grep '\[vps_claude_code\]$' | grep -qi 'linger' || bad "step 10 vps_claude_code line lacks linger"
# #4404: the terms page names every role of the first play of site.yml (read from it, no hand list), says the run as root is the customer's paste, and has the Risks lines
SY=${3:-$D/modules/vps-builder/site.yml}
roles=$(awk '/^- name:/{n++} n==1 && /role: /{sub(/.*role: /,""); sub(/[ ,}].*/,""); print}' "$SY")
[ -n "$roles" ] || bad "no roles read from site.yml"
root=$(awk '/^## /{k=($0=="## What step 10 changes as root");next} k' "$T")
[ -n "$root" ] || bad "no What step 10 changes as root part"
for r in $roles; do
  echo "$root" | grep -q "^- .*\[$r\]\$" || bad "terms: no line ending in [$r]"
done
risks=$(awk '/^## /{k=($0=="## Risks");next} k' "$T")
echo "$risks" | grep -qi 'lost login' || bad "Risks: no lost login line"
echo "$risks" | grep -qi 'root ssh login' || bad "Risks: no root ssh login line"
echo "$risks" | grep -qi 'reboot' || bad "Risks: no reboot line"
grep -qF 'as root only where a step says so' "$T" && bad "terms: old Claude-as-root sentence"
grep -qi 'board' "$T" && bad "terms: the word board"
grep '^Data flow: ' "$Q" | sed 's/^Data flow: //; s/ (.*//' | while read -r d; do
  grep -qi -- "$d" "$T" || { echo "FAIL flow not in terms: $d"; exit 1; }
done || f=1
# #4646: the days the terms page promises equal retention_days in every consent profile
PD=${PROFILES_DIR:-$D/wiki/legal/consent-profiles}
promised=$(echo "$keep" | grep -o '(\([0-9][0-9]*\) days in the current profiles)' | sed 's/[^0-9]//g' | sort -u)
[ "$(echo "$promised" | grep -c .)" = 1 ] || bad "terms: retention days not one number in What we keep (got: $(echo $promised))"
nprof=0
for pf in "$PD"/*.json; do
  [ -e "$pf" ] || break
  nprof=$((nprof+1))
  got=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["retention_days"])' "$pf" 2>/dev/null)
  [ "$got" = "$promised" ] || bad "terms promise $promised days, $(basename "$pf") has ${got:-none}"
done
[ "$nprof" -gt 0 ] || bad "no consent profiles in $PD"
[ $f = 0 ] && echo "ok customer docs"
exit $f
