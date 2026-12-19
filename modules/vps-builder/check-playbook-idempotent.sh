#!/bin/sh
# Apply an Ansible playbook twice; fail if the SECOND run changes or
# fails anything (idempotence, #1274). First run must succeed.
# Usage: check-playbook-idempotent.sh PLAYBOOK [ansible-playbook args]
# CI runs it in a throwaway container (see wiki/howto/vps-idempotence-ci.md).
[ $# -ge 1 ] || { echo "usage: $0 PLAYBOOK [ARGS...]"; exit 2; }
PB=$1; shift
export ANSIBLE_NOCOLOR=1
out1=$(ansible-playbook "$PB" "$@" 2>&1) || { echo "$out1" | tail -20; echo "FAIL: first run failed"; exit 1; }
out2=$(ansible-playbook "$PB" "$@" 2>&1); rc=$?
recap=$(echo "$out2" | grep -E '^[^ ]+ +: ok=')
[ -n "$recap" ] || { echo "$out2" | tail -20; echo "FAIL: no recap in second run"; exit 1; }
if [ $rc -ne 0 ] || echo "$recap" | grep -vqE 'changed=0 .*failed=0'; then
  echo "$out2" | grep -E '^(changed|fatal):' 
  echo "$recap"
  echo "FAIL: second run is not clean (not idempotent)"; exit 1
fi
echo "$recap"
echo "OK: second run changed nothing"
