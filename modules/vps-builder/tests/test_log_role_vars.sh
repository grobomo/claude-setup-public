#!/bin/sh
# Wiring test for vps_log_receiver/_sender (#68): the values the
# logging role gets must not be empty. Stubs: vps_log_cert tasks
# (its REAL defaults are kept) and the rhel-system-roles logging
# role (asserts its inputs); the root-only retention cron is off
# (vps_log_retention_cron=false). No root, no changes to the host.
# Catches wiki/rca/0002-log-role-ca-cert-empty.md (include_role
# hid vps_log_cert defaults). Needs ansible-core.
# shellcheck disable=SC2016,SC2034
command -v ansible-playbook >/dev/null || { echo "needs ansible-core"; exit 2; }
SRC=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/roles"
for r in vps_log_receiver vps_log_sender; do cp -r "$SRC/roles/$r" "$T/roles/"; done
# Stub cert role: real defaults, no tasks that touch /etc.
mkdir -p "$T/roles/vps_log_cert/tasks"
cp -r "$SRC/roles/vps_log_cert/defaults" "$T/roles/vps_log_cert/"
echo '- ansible.builtin.debug: {msg: cert stub}' > "$T/roles/vps_log_cert/tasks/main.yml"
# Stub logging role in a fake collection.
L=$T/ac/ansible_collections/redhat/rhel_system_roles/roles/logging/tasks
mkdir -p "$L"
cat > "$L/main.yml" <<'Y'
- ansible.builtin.assert:
    that:
      - logging_pki_files.0.ca_cert | d('') | length > 0
      - logging_pki_files.0.cert | d('') | length > 0
      - logging_pki_files.0.private_key | d('') | length > 0
    fail_msg: "PKI-EMPTY {{ logging_pki_files }}"
- ansible.builtin.shell: "echo '{{ logging_inputs | map(attribute='type') | join(',') }}' >> {{ calls }}"
  when: calls is defined
# what the sender call carries for the box socket (#5427)
- ansible.builtin.copy:
    content: "{{ logging_custom_templates | d([]) | join('\n') }}"
    dest: "{{ calls }}.tpl.{{ logging_inputs | map(attribute='type') | join('-') }}"
  when: calls is defined
Y
printf 'namespace: redhat\nname: rhel_system_roles\nversion: 0.0.1\n' > "$T/ac/ansible_collections/redhat/rhel_system_roles/galaxy.yml"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | grep -E 'PKI|ERROR|fatal' | cut -c1-200; fail=$((fail+1)); fi; }
play() {
  printf -- '- hosts: localhost\n  connection: local\n  gather_facts: false\n  roles: [%s]\n' "$1" > "$T/p.yml"
  shift
  out=$(ANSIBLE_ROLES_PATH=$T/roles ANSIBLE_COLLECTIONS_PATH=$T/ac ANSIBLE_NOCOLOR=1 \
    ansible-playbook -i localhost, "$T/p.yml" -e vps_log_manage_firewall=false -e vps_log_box_dir=false -e '{"vps_log_retention_cron":false}' "$@" 2>&1)
  rc=$?
}
play vps_log_receiver -e '{"vps_log_permitted_clients":["web1.example.org"]}'
check "1 receiver: logging role gets CA, cert, key" '[ $rc -eq 0 ]'
play vps_log_sender -e vps_log_server=log1.example.org -e vps_log_server_name=log1.example.org
check "2 sender: logging role gets CA, cert, key" '[ $rc -eq 0 ]'
# 3: one host in BOTH groups (VPS2 in step 4). Each logging call
# purges the rsyslog config, so the LAST call must still have the
# remote input, or the host stops receiving (#68, 2026-12-12).
printf '[log_receivers]\nlocalhost\n[log_senders]\nlocalhost\n' > "$T/inv"
cat > "$T/p.yml" <<'Y'
- hosts: log_receivers
  connection: local
  gather_facts: false
  roles: [vps_log_receiver]
- hosts: log_senders
  connection: local
  gather_facts: false
  roles: [vps_log_sender]
Y
out=$(ANSIBLE_ROLES_PATH=$T/roles ANSIBLE_COLLECTIONS_PATH=$T/ac ANSIBLE_NOCOLOR=1 \
  ansible-playbook -i "$T/inv" "$T/p.yml" -e vps_log_manage_firewall=false -e vps_log_box_dir=false -e '{"vps_log_retention_cron":false}' \
  -e calls="$T/calls" -e vps_log_server=log1.example.org \
  -e vps_log_server_name=log1.example.org \
  -e '{"vps_log_permitted_clients":["web1.example.org"]}' 2>&1); rc=$?
last=$(tail -n 1 "$T/calls" 2>/dev/null); echo "calls: $(tr "\n" " " < "$T/calls" 2>/dev/null)"
check "3 host in both groups: last config still receives" \
  '[ $rc -eq 0 ] && [ "$last" = "basics,remote" ]'
# 4: the box socket is in the sender call: a socket input bound to
# a ruleset whose only action is the forward output, no file output
# (#5427). Read from the files the stub wrote for every call.
tpl=$(cat "$T"/calls.tpl.* 2>/dev/null)
check "4 sender call carries the box socket, forward only" \
  'echo "$tpl" | grep -q "Socket=\"/run/console-runner/log.sock\"" && echo "$tpl" | grep -q "ruleset=\"console_box\"" && echo "$tpl" | grep -q "call to_log_host" && ! echo "$tpl" | grep -qE "local_files|omfile"'
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
