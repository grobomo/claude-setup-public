#!/bin/bash
# Plays roles/vps_selinux locally with stubs (#4299): a local connection must
# not reboot; it prints the reboot-by-hand notice once.
R=$(cd "$(dirname "$0")/.." && pwd)
command -v ansible-playbook >/dev/null || { echo "SKIP no ansible-playbook"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
W=$T/play; mkdir -p "$W/roles" "$T/hardening/selinux"
ln -s "$R/roles/vps_selinux" "$W/roles/vps_selinux"
printf '#!/bin/sh\necho "set-selinux-mode stub"\n' > "$T/hardening/selinux/set-selinux-mode.sh"
chmod +x "$T/hardening/selinux/set-selinux-mode.sh"
printf 'localhost ansible_connection=local\n' > "$W/inv"
cat > "$W/play.yml" <<'Y'
- hosts: localhost
  gather_facts: false
  roles: [vps_selinux]
Y
stub() { printf '#!/bin/sh\necho %s\n' "$1" > "$W/ge"; chmod +x "$W/ge"; }
run() { (cd "$W" && ANSIBLE_ROLES_PATH="$W/roles" ANSIBLE_NOCOLOR=1 \
  ansible-playbook -i inv play.yml -e vps_selinux_getenforce_cmd="$W/ge" "$@" 2>&1); }
pass=0; fail=0
ck() { if [ "$2" = ok ]; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
N="reboot by hand: SELinux needs"
stub Disabled; o=$(run)
{ [ "$(echo "$o" | grep -c "$N")" = 1 ] && echo "$o" | grep -q "failed=0" &&
  ! echo "$o" | grep -q "Reboot to relabel.*changed"; } && ck "1 Disabled: notice once, failed=0" ok || { echo "$o"; ck "1 Disabled: notice once, failed=0" no; }
o=$(run --check)
echo "$o" | grep -q "failed=0" && ck "2 Disabled --check: failed=0" ok || { echo "$o"; ck "2 Disabled --check: failed=0" no; }
stub Permissive; o=$(run)
{ ! echo "$o" | grep -q "$N" && echo "$o" | grep -q "failed=0"; } && ck "3 Permissive: no notice" ok || ck "3 Permissive: no notice" no
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
