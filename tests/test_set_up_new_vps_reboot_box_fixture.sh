#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4382: the reboot box test fails when 5d names only the updates
# notice (a guide copy) and when a fixture handler is not covered.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$D/tests/test_set_up_new_vps_reboot_box.sh
G=$D/wiki/howto/set-up-new-vps.md
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
f=0
sed 's/starts with `reboot by hand:`/starts with `reboot by hand: a reboot is needed`/' "$G" > "$W/g.md"
RUN_LOCAL_TESTS_SANDBOX=1 bash "$T" "$W/g.md" >/dev/null && { echo "FAIL narrowed 5d passed"; f=1; }
mkdir -p "$W/r/x/handlers"
printf 'a:\n  m: |\n    reboot by hand: other words\n' > "$W/r/x/handlers/main.yml"
sed 's/starts with `reboot by hand:`/starts with `reboot by hand: a`/' "$G" > "$W/h.md"
RUN_LOCAL_TESTS_SANDBOX=1 bash "$T" "$W/h.md" "$W/r" >/dev/null && { echo "FAIL fixture notice passed"; f=1; }
RUN_LOCAL_TESTS_SANDBOX=1 bash "$T" "$G" "$W/r" >/dev/null || { echo "FAIL shared prefix failed"; f=1; }
# #4609: the new run-log test finds both lines with the 5d grep boxes and
# fails on a guide copy whose reboot box anchors with ^ (a stub
# ansible-playbook prints the yaml-format lines when none is installed).
L=$D/modules/vps-builder/tests/test_guide_run_log_lines.sh
mkdir -p "$W/bin"
printf '%s\n' '#!/bin/sh' "echo \"    msg: 'before: 7 failing; after: 2 failing []'\"" 'echo "    msg: reboot by hand: a reboot is needed."' > "$W/bin/ansible-playbook"
chmod +x "$W/bin/ansible-playbook"
sed "s/grep -F 'reboot by hand:'/grep '^reboot by hand:'/" "$G" > "$W/a.md"
PATH=$W/bin:$PATH bash "$L" "$G" >/dev/null || { echo "FAIL run-log test on real guide"; f=1; }
PATH=$W/bin:$PATH bash "$L" "$W/a.md" >/dev/null && { echo "FAIL anchored reboot box passed"; f=1; }
[ $f = 0 ] && echo ok
exit $f
