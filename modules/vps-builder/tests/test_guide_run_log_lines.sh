#!/usr/bin/env bash
# #4609: the two read-only grep boxes in part 5d of the set-up guide
# find the `before:` line and the `reboot by hand:` notice in a log
# really played with modules/vps-builder/ansible.cfg (yaml result
# format). Skips when ansible-playbook is missing.
# Usage: bash modules/vps-builder/tests/test_guide_run_log_lines.sh [GUIDE]
set -u
M=$(cd "$(dirname "$0")/.." && pwd)
G=${1:-$M/../../wiki/howto/set-up-new-vps.md}
command -v ansible-playbook >/dev/null 2>&1 || { echo "skip: ansible-playbook missing"; exit 0; }
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mkdir -p "$W/vb"
# stub reboot check: --help works, -r says a reboot is needed (exit 1)
printf '#!/bin/sh\n[ "$1" = -r ] && exit 1\nexit 0\n' > "$W/stub"; chmod +x "$W/stub"
cat > "$W/play.yml" <<Y
- hosts: all
  gather_facts: false
  vars:
    vps_updates_reboot: true
    vps_updates_restart_cmd: $W/stub
  tasks:
    - name: Say the before line
      ansible.builtin.debug:
        msg: "before: 7 failing; after: 2 failing []"
    - name: Reboot tasks of vps_updates
      ansible.builtin.include_role:
        name: vps_updates
        tasks_from: reboot.yml
Y
ANSIBLE_CONFIG=$M/ansible.cfg ANSIBLE_ROLES_PATH=$M/roles \
  ansible-playbook -i localhost, -c local "$W/play.yml" 2>&1 | tee "$W/vb/real-run.log" >/dev/null
f=0
part=$(awk '/^### 5d\./{p=1;next} /^##+ /{p=0} p' "$G")
lset=$(echo "$part" | grep -m1 '^    L=' | sed 's/^    //')
for key in 'before:' 'reboot by hand:'; do
  box=$(echo "$part" | grep -E '^    grep .* \$L$' | grep -F -- "'$key'" | head -1 | sed 's/^    //')
  if [ -z "$box" ]; then echo "FAIL 5d has no box for '$key'"; f=1; continue; fi
  out=$(HOME=$W bash -c "$lset; $box")
  if [ -n "$out" ]; then echo "ok '$key' box found: $out"
  else echo "FAIL box '$box' printed nothing"; f=1; fi
done
exit $f
