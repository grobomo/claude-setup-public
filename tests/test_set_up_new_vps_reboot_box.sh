#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4306: part 5d of the set-up-new-vps guide holds a manual reboot box
# after the status box. #4382: 5d names a prefix that every
# `reboot by hand:` notice of every role handler starts with.
# Usage: bash tests/test_set_up_new_vps_reboot_box.sh [GUIDE [ROLES_DIR]]
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
G=${1:-$D/wiki/howto/set-up-new-vps.md}
R=${2:-$D/modules/vps-builder/roles}
f=0
bad() { echo "FAIL $1"; f=1; }
notices=$(grep -ho 'reboot by hand:.*' "$R"/*/handlers/main.yml 2>/dev/null)
[ -n "$notices" ] || bad "no reboot by hand notice found in role handlers"
part=$(awk '/^### 5d\./{p=1;next} /^##+ /{p=0} p' "$G")
prefixes=$(echo "$part" | grep -o '`reboot by hand:[^`]*`' | tr -d '`')
[ -n "$prefixes" ] || bad "5d names no reboot by hand prefix"
while IFS= read -r n; do
  [ -n "$n" ] || continue
  ok=0
  while IFS= read -r p; do
    [ -n "$p" ] && [ "${n#"$p"}" != "$n" ] && ok=1
  done <<< "$prefixes"
  [ $ok = 1 ] || bad "5d prefix does not cover notice: $n"
done <<< "$notices"
echo "$part" | grep -qF 'trial: done, change kept' || bad "5d lacks trial-end condition"
s=$(echo "$part" | grep -n 'sudo sh \$F status' | head -1 | cut -d: -f1)
r=$(echo "$part" | grep -n '^    sudo systemctl reboot$' | head -1 | cut -d: -f1)
[ -n "$s" ] || bad "no status box in 5d"
[ -n "$r" ] || bad "no reboot box in 5d"
[ -n "$s" ] && [ -n "$r" ] && [ "$r" -gt "$s" ] || bad "reboot box not after status box"
echo "$part" | grep -B3 '^    sudo systemctl reboot$' | grep -qF '[customer box]' || bad "reboot box not marked customer box"
# #4482: the reboot ended the tmux session: a `tmux new -s setup` box
# comes after the reboot box and before the next `claude -c`.
t=$(echo "$part" | grep -n '^    tmux new -s setup$' | head -1 | cut -d: -f1)
c=$(echo "$part" | grep -n 'claude -c' | awk -F: -v r="${r:-0}" '$1>r{print $1; exit}')
[ -n "$t" ] && [ -n "${r:-}" ] && [ "$t" -gt "$r" ] || bad "no tmux new -s setup box after reboot box"
[ -n "$t" ] && [ -n "$c" ] && [ "$t" -lt "$c" ] || bad "tmux new -s setup box not before claude -c"
echo "$part" | grep -qF 'claude -c' || bad "no claude -c after reboot"
[ $f = 0 ] && echo ok
exit $f
