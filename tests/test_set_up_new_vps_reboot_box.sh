#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4306: part 5d of the set-up-new-vps guide holds a manual reboot box
# after the status box, named by the vps_updates reboot notice.
# Usage: bash tests/test_set_up_new_vps_reboot_box.sh [GUIDE]
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
G=${1:-$D/wiki/howto/set-up-new-vps.md}
H=$D/modules/vps-builder/roles/vps_updates/handlers/main.yml
f=0
bad() { echo "FAIL $1"; f=1; }
notice=$(grep -o 'reboot by hand: a reboot is needed' "$H" | head -1)
[ -n "$notice" ] || bad "notice words not found in the handler file"
part=$(awk '/^### 5d\./{p=1;next} /^##+ /{p=0} p' "$G")
echo "$part" | grep -qF "$notice" || bad "5d does not name the notice"
echo "$part" | grep -qF 'trial: done, change kept' || bad "5d lacks trial-end condition"
s=$(echo "$part" | grep -n 'sudo sh \$F status' | head -1 | cut -d: -f1)
r=$(echo "$part" | grep -n '^    sudo systemctl reboot$' | head -1 | cut -d: -f1)
[ -n "$s" ] || bad "no status box in 5d"
[ -n "$r" ] || bad "no reboot box in 5d"
[ -n "$s" ] && [ -n "$r" ] && [ "$r" -gt "$s" ] || bad "reboot box not after status box"
echo "$part" | grep -B3 '^    sudo systemctl reboot$' | grep -qF '[customer box]' || bad "reboot box not marked customer box"
echo "$part" | grep -qF 'claude -c' || bad "no claude -c after reboot"
[ $f = 0 ] && echo ok
exit $f
