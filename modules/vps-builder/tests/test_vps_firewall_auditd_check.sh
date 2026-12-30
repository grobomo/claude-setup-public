#!/bin/bash
# shellcheck disable=SC1091,SC2016,SC2034,SC2119,SC2120
. "$(dirname "$0")/../../../tests/lib/hermetic-header.sh"
# Roles vps_firewall and vps_auditd in --check mode (#4366): without the daemon
# binary the system role is skipped and a would-install line prints; with it
# the system role runs. The system roles are stubs in a fake collection that
# print STUB-RAN. Needs ansible-playbook (ANSIBLE_PLAYBOOK overrides); skips without.
R=$(cd "$(dirname "$0")/.." && pwd)/roles
AP=${ANSIBLE_PLAYBOOK:-ansible-playbook}
command -v "$AP" >/dev/null 2>&1 || { echo "SKIP: no ansible-playbook"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 2
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -25; fail=$((fail+1)); fi; }
C=$T/ac/ansible_collections/redhat/rhel_system_roles
for r in firewall auditd; do
  mkdir -p "$C/roles/$r/tasks"
  printf -- '- ansible.builtin.debug: {msg: "STUB-RAN %s"}\n' "$r" > "$C/roles/$r/tasks/main.yml"
done
printf 'namespace: redhat\nname: rhel_system_roles\nversion: 0.0.1\n' > "$C/galaxy.yml"
cat > play.yml <<'EOS'
- hosts: localhost
  connection: local
  become: false
  gather_facts: false
  roles: [vps_firewall, vps_auditd]
EOS
run() { out=$(ANSIBLE_ROLES_PATH=$R ANSIBLE_COLLECTIONS_PATH=$T/ac ANSIBLE_NOCOLOR=1 "$AP" -i localhost, play.yml --check \
    -e vps_firewall_daemon_path="$T/firewalld" -e vps_auditd_daemon_path="$T/auditd" -e ansible_user=nobody-root-test "$@" 2>&1); rc=$?; }
rm -f firewalld auditd
run
check "1 --check, no binaries: exits 0, failed=0" '[ $rc -eq 0 ] && echo "$out" | grep -qE "failed=0"'
check "2 both would-install lines print" 'echo "$out" | grep -q "would install firewalld" && echo "$out" | grep -q "would install the audit package"'
check "3 firewall include_role is skipped" 'echo "$out" | grep -A2 "TASK \[Firewall on, ssh allowed" | grep -q "skipping:"'
check "4 auditd include_role is skipped" 'echo "$out" | grep -A2 "TASK \[Audit rules + log group" | grep -q "skipping:"'
check "5 neither system role ran" '! echo "$out" | grep -q "STUB-RAN"'
touch firewalld auditd
run
check "6 --check, binaries present: both system roles run, no would-install line" '[ $rc -eq 0 ] && echo "$out" | grep -q "STUB-RAN firewall" && echo "$out" | grep -q "STUB-RAN auditd" && ! echo "$out" | grep -q "would install"'
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
