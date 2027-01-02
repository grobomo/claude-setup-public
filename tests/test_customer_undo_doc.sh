#!/usr/bin/env bash
# #3642: wiki/howto/customer-undo-assisted-session.md keeps its shape:
# an Index line, numbered steps each with a Check: and an Undo: line,
# code blocks <= 38 columns, the provider named only as "your
# provider", and step 8 of assisted-console-run.md links the page.
# PAGE / RUN override the pages (mutations).
# Usage: bash tests/test_customer_undo_doc.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
PAGE=${PAGE:-$D/wiki/howto/customer-undo-assisted-session.md}
RUN=${RUN:-$D/wiki/howto/assisted-console-run.md}
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }

grep -q '^<!-- Index: ' "$PAGE" && ok "Index line" || bad "no Index line"
# every step: Check: and Undo: line
out=$(awk '
  function end_step() { if (n > 0) {
    if (!chk) print "FAIL step " n ": no Check: line"
    if (!und) print "FAIL step " n ": no Undo: line" } }
  /^### [0-9]+\. / {end_step(); n++; chk=0; und=0}
  /^Check: / {chk=1}
  /^Undo: / {und=1}
  END {end_step(); if (n < 6) print "FAIL only " n " steps"}' "$PAGE")
if [ -z "$out" ]; then ok "Check: and Undo: in every step"
else echo "$out"; bad "Check:/Undo: lines"; fi
long=$(awk '/^```/ {b=!b; next} b && length($0) > 38 {print length($0)": "$0}' "$PAGE")
[ -z "$long" ] && ok "code blocks <= 38 columns" || { echo "$long"; bad "code block over 38 columns"; }
grep -q 'KEYHASH12' "$PAGE" && ok "names KEYHASH12" || bad "no KEYHASH12"
for w in 'authorized_keys' 'password' 'sub-user' 'token'; do
  grep -q -- "$w" "$PAGE" || bad "page lacks $w"
done
grep -qi 'your provider' "$PAGE" && ok "your provider" || bad "no 'your provider'"
# step 8's Undo: line links the new page; the Open list lost the key item
s8=$(awk '/^### 8\. /{f=1;next} /^### 9\. /{f=0} f' "$RUN")
echo "$s8" | grep '^Undo: ' | grep -q 'customer-undo-assisted-session.md' &&
  ok "step 8 Undo links the page" || bad "step 8 Undo does not link the page"
awk '/^## Open/{f=1} f' "$RUN" | grep -qi 'added SSH key' &&
  bad "Open list still has the key removal" || ok "Open list dropped key removal"
# #3738: the key-list block shows KEYHASH12 and both fingerprints
blk() { awk '/^### [0-9]+\. /{f=0} /^### [0-9]+\. List the keys/{f=1} f && /^```/{c++; next} f && c==1' "$1"; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/.ssh"
for i in 1 2; do ssh-keygen -q -t ed25519 -N '' -C "k$i" -f "$T/k$i"; cat "$T/k$i.pub" >> "$T/.ssh/authorized_keys"; done
blk "$PAGE" > "$T/blk.sh"
grep -q ssh-keygen "$T/blk.sh" && ok "key-list block has ssh-keygen" || bad "key-list block has no ssh-keygen"
got=$(HOME=$T bash "$T/blk.sh" 2>&1)
want=""
while read -r l || [ -n "$l" ]; do
  want+="$(printf %s "$l" | sha256sum | cut -c1-12)
$(echo "$l" | ssh-keygen -lf -)
$(echo "$l" | ssh-keygen -E md5 -lf -)
"
done < "$T/.ssh/authorized_keys"
[ "$got" = "${want%$'\n'}" ] && ok "block output: hash12, SHA256, MD5 per key" || { echo "$got"; bad "block output differs"; }
# #3891: the key-removal block removes one key by KEYHASH12
rb() { awk '/^### [0-9]+\. /{f=0} /^### [0-9]+\. Remove the key from/{f=1} f && /^```/{c++; next} f && c==1' "$1"; }
rb "$PAGE" > "$T/rm.sh"
H=$(mkdir -p "$T/h1/.ssh" "$T/h2/.ssh"; for h in h1 h2; do cp "$T/.ssh/authorized_keys" "$T/$h/.ssh/"; chmod 644 "$T/$h/.ssh/authorized_keys"; done; printf %s "$(head -n1 "$T/.ssh/authorized_keys")" | sha256sum | cut -c1-12)
k2=$(sed -n 2p "$T/.ssh/authorized_keys")
HOME=$T/h1 K=$H bash "$T/rm.sh" >/dev/null 2>&1
A=$T/h1/.ssh/authorized_keys
[ "$(cat "$A")" = "$k2" ] && [ "$(stat -c %a "$A")" = 600 ] && ok "key removed by KEYHASH12, mode 0600" || bad "key removal case 1"
grep -qxF "$(head -n1 "$T/.ssh/authorized_keys")" "$A.bak" && ok "backup holds the removed line" || bad "backup lacks removed line"
before=$(cksum < "$T/h2/.ssh/authorized_keys")
HOME=$T/h2 K=000000000000 bash "$T/rm.sh" >/dev/null 2>&1
[ "$(cksum < "$T/h2/.ssh/authorized_keys")" = "$before" ] && [ "$(stat -c %a "$T/h2/.ssh/authorized_keys")" = 644 ] && ok "no match: file unchanged" || bad "no-match case changed the file"
# #4533: a last line with no trailing newline is listed and removed too
mkdir -p "$T/n1/.ssh" "$T/n2/.ssh"
printf '%s\n%s' "$(sed -n 1p "$T/.ssh/authorized_keys")" "$k2" > "$T/n1/.ssh/authorized_keys"
cp "$T/n1/.ssh/authorized_keys" "$T/n2/.ssh/authorized_keys"
H2=$(printf %s "$k2" | sha256sum | cut -c1-12)
HOME=$T/n1 bash "$T/blk.sh" 2>&1 | grep -qx "$H2" && ok "list shows no-newline last key" || bad "list misses no-newline last key"
HOME=$T/n1 K=$H2 bash "$T/rm.sh" >/dev/null 2>&1
[ "$(cat "$T/n1/.ssh/authorized_keys")" = "$(sed -n 1p "$T/.ssh/authorized_keys")" ] && ok "no-newline last key removed" || bad "no-newline last key kept"
cmp -s "$T/n1/.ssh/authorized_keys.bak" "$T/n2/.ssh/authorized_keys" && ok "backup is the file unchanged" || bad "backup differs"
HOME=$T/n2 K=$H bash "$T/rm.sh" >/dev/null 2>&1
[ "$(cat "$T/n2/.ssh/authorized_keys")" = "$k2" ] && ok "no-newline last key of another hash kept" || bad "other last key lost"
# #4479: a login that cannot read the file gets one cannot-change line
if [ "$(id -u)" = 0 ]; then echo "SKIP unreadable-file case (root reads everything)"
else
  mkdir -p "$T/h3/.ssh"; cp "$T/.ssh/authorized_keys" "$T/h3/.ssh/"; chmod 000 "$T/h3/.ssh/authorized_keys"
  o=$(HOME=$T/h3 K=$H bash "$T/rm.sh" 2>&1)
  [ "$o" = "cannot change $T/h3/.ssh/authorized_keys: use sudo -i" ] && ok "unreadable file: cannot-change line only" || { echo "$o"; bad "unreadable-file case"; }
  chmod 600 "$T/h3/.ssh/authorized_keys"
  [ "$(cat "$T/h3/.ssh/authorized_keys")" = "$(cat "$T/.ssh/authorized_keys")" ] && [ ! -e "$T/h3/.ssh/authorized_keys.new" ] && ok "unreadable file: nothing changed" || bad "unreadable case changed files"
fi
# #5193: the deploy-account step removes the account and its sudoers file
# (name and path come from the vps_deploy_user role, so a rename fails here)
R=$D/modules/vps-builder/roles/vps_deploy_user
UN=$(sed -n 's/^vps_deploy_user: *//p' "$R/defaults/main.yml")
SF=$(sed -n 's|.*dest: "\(/etc/sudoers.d/\)90-{{ vps_deploy_user }}".*|\190-'"$UN"'|p' "$R/tasks/main.yml")
[ -n "$UN" ] && [ -n "$SF" ] && ok "role gives account $UN and file $SF" || bad "role name/path not found"
db() { awk '/^### [0-9]+\. /{f=0} /^### [0-9]+\. Remove the deploy account/{f=1} f && /^```/{c++; next} f && c==1' "$1"; }
db "$PAGE" > "$T/deploy.sh"
[ -s "$T/deploy.sh" ] && ok "deploy-account box found" || bad "no deploy-account step"
mkdir -p "$T/bin"
for c in sudo userdel rm; do
  printf '#!/bin/sh\necho "%s $*" >> "$LOG"\n' "$c" > "$T/bin/$c"
  chmod +x "$T/bin/$c"
done
# stand-in sudo only logs: it never runs the command after it
printf '#!/bin/sh\necho "$WHO"\n' > "$T/bin/whoami"; chmod +x "$T/bin/whoami"
LOG=$T/log1 WHO=other PATH=$T/bin:$PATH bash "$T/deploy.sh" >/dev/null 2>&1
[ "$(cat "$T/log1" 2>/dev/null)" = "sudo userdel -r $UN
sudo rm -f $SF" ] && ok "box calls userdel -r and rm -f on the role's names" || { cat "$T/log1" 2>/dev/null; bad "deploy box calls differ"; }
LOG=$T/log2 WHO=$UN PATH=$T/bin:$PATH bash "$T/deploy.sh" > "$T/out2" 2>&1
[ ! -e "$T/log2" ] && [ -s "$T/out2" ] && ok "logged in as $UN: message, nothing removed" || bad "box ran as the account itself"
# the provider step comes after the key-list step and names KEYHASH12 fingerprints
awk '/^### [0-9]+\. /{n++} /List the keys/ && /^###/{a=n} /provider/ && /^### /&&/Remove the key/{b=n} END{exit !(a && b>a)}' "$PAGE" && ok "provider removal after key list" || bad "provider removal not after key list"
awk '/^### [0-9]+\. Remove the key at/{f=1;next} /^### /{f=0} f' "$PAGE" | grep -q 'fingerprint shown next to KEYHASH12' && ok "provider step matches fingerprint" || bad "provider step lacks fingerprint match"
bash "$D/tests/test_assisted_console_run_doc.sh" >/dev/null 2>&1 &&
  ok "assisted console run test passes" || bad "assisted console run test fails"
echo "failures: $fails"
[ "$fails" = 0 ]
