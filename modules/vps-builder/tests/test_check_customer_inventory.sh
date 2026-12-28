#!/bin/bash
# Tests check-customer-inventory (#3788) with stub inventory JSON.
# shellcheck disable=SC2034,SC2016
HERE=$(cd "$(dirname "$0")/.." && pwd); S=$HERE/check-customer-inventory
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out"; fail=$((fail+1)); fi; }
run() { printf '%s' "$1" > "$T/inv.json"; out=$(ANSIBLE_INVENTORY_CMD="cat $T/inv.json" python3 -I "$S" 2>&1); rc=$?; }
for var in vps_remote_workers vps_worker_ctl_pubkey_file vps_claude_ro_pubkey_file vps_heartbeat_repo; do
  run '{"_meta":{"hostvars":{"web1":{"'$var'":"x"},"web2":{}}},"all":{"hosts":["web1","web2"]}}'
  check "$var set: exit 2, names host and setting" '[ $rc -eq 2 ] && [ "$out" = "web1: $var is set (fleet-only)" ]'
done
for g in log_senders log_receivers; do
  run '{"_meta":{"hostvars":{"web1":{},"web2":{}}},"all":{"children":["'$g'"],"hosts":["web2"]},"'$g'":{"hosts":["web1"]}}'
  check "group $g: exit 2, names host and group" '[ $rc -eq 2 ] && [ "$out" = "web1: in group $g (fleet-only)" ]'
done
run '{"_meta":{"hostvars":{"web1":{},"web2":{}}},"all":{"children":["parent"]},"parent":{"children":["log_senders"]},"log_senders":{"hosts":["web2"]}}'
check "nested group member is caught" '[ $rc -eq 2 ] && echo "$out" | grep -q "^web2: in group log_senders"'
run '{"_meta":{"hostvars":{"web1":{"ansible_host":"h"},"web2":{}}},"all":{"hosts":["web1","web2"]}}'
check "clean inventory: ok 2 hosts" '[ $rc -eq 0 ] && [ "$out" = "customer inventory ok 2 hosts" ]'
out=$(ANSIBLE_INVENTORY_CMD="false" python3 -I "$S" 2>&1); rc=$?
check "unreadable inventory exits 3" '[ $rc -eq 3 ]'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
