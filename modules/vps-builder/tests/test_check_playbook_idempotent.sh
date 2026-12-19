#!/bin/sh
# shellcheck disable=SC2034
# Tests check-playbook-idempotent.sh (#1274) with fixture playbooks that
# only touch a temp dir. Needs ansible-core.
HERE=$(cd "$(dirname "$0")/.." && pwd); S=$HERE/check-playbook-idempotent.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 2
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -8; fail=$((fail+1)); fi; }
run() { out=$(sh "$S" "$@" 2>&1); rc=$?; }
cat > good.yml <<P
- hosts: localhost
  connection: local
  gather_facts: false
  tasks:
    - ansible.builtin.copy: {content: "x\n", dest: $T/f}
P
cat > bad.yml <<P
- hosts: localhost
  connection: local
  gather_facts: false
  tasks:
    - ansible.builtin.shell: echo hi >> $T/g
P
cat > broken.yml <<P
- hosts: localhost
  connection: local
  gather_facts: false
  tasks:
    - ansible.builtin.command: /nonexistent-cmd
P
run good.yml
check "1 idempotent playbook passes" '[ $rc -eq 0 ] && echo "$out" | grep -q "^OK"'
run bad.yml
check "2 always-changing playbook fails" '[ $rc -eq 1 ] && echo "$out" | grep -q "not idempotent"'
run broken.yml
check "3 broken first run fails" '[ $rc -eq 1 ] && echo "$out" | grep -q "first run failed"'
run
check "4 no args: usage" '[ $rc -eq 2 ]'
out=$(cd "$HERE" && ANSIBLE_ROLES_PATH=$HERE/roles ansible-playbook -i localhost, idempotence-check.yml --syntax-check 2>&1); rc=$?
check "5 CI playbook has valid syntax" '[ $rc -eq 0 ]'
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
