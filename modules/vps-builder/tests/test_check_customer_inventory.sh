#!/bin/bash
# Tests check-customer-inventory (#3788) with stub inventory JSON.
# shellcheck disable=SC2034,SC2016,SC2088
HERE=$(cd "$(dirname "$0")/.." && pwd); S=$HERE/check-customer-inventory
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out"; fail=$((fail+1)); fi; }
run() { printf '%s' "$1" > "$T/inv.json"; out=$(ANSIBLE_INVENTORY_CMD="cat $T/inv.json" python3 -I "$S" 2>&1); rc=$?; }
for var in vps_remote_workers vps_worker_ctl_pubkey_file vps_claude_ro_pubkey_file vps_heartbeat_repo vps_deploy_key_any_source; do
  run '{"_meta":{"hostvars":{"web1":{"'$var'":"x","vps_deploy_pubkey":"k"},"web2":{"vps_deploy_pubkey":"k"}}},"all":{"hosts":["web1","web2"]}}'
  check "$var set: exit 2, names host and setting" '[ $rc -eq 2 ] && [ "$out" = "web1: $var is set (fleet-only)" ]'
done
run '{"_meta":{"hostvars":{"web1":{"vps_deploy_key_any_source":false,"vps_deploy_pubkey":"k"}}},"all":{"hosts":["web1"]}}'
check "any_source set to false: exit 2, names host and setting" '[ $rc -eq 2 ] && [ "$out" = "web1: vps_deploy_key_any_source is set (fleet-only)" ]'
for inv in '{"_meta":{"hostvars":{}}}' '{"_meta":{"hostvars":{}},"all":{"children":["ungrouped"]}}' '{"_meta":{"hostvars":{}},"all":{"hosts":[]}}'; do
  run "$inv"
  check "no host: exit 2, one line, no ok line" '[ $rc -eq 2 ] && [ "$out" = "no host in the inventory: nothing checked" ]'
done
for g in log_senders log_receivers; do
  run '{"_meta":{"hostvars":{"web1":{"vps_deploy_pubkey":"k"},"web2":{"vps_deploy_pubkey":"k"}}},"all":{"children":["'$g'"],"hosts":["web2"]},"'$g'":{"hosts":["web1"]}}'
  check "group $g: exit 2, names host and group" '[ $rc -eq 2 ] && [ "$out" = "web1: in group $g (fleet-only)" ]'
done
run '{"_meta":{"hostvars":{"web1":{"vps_deploy_pubkey":"k"},"web2":{"vps_deploy_pubkey":"k"}}},"all":{"children":["parent"]},"parent":{"children":["log_senders"]},"log_senders":{"hosts":["web2"]}}'
check "nested group member is caught" '[ $rc -eq 2 ] && echo "$out" | grep -q "^web2: in group log_senders"'
run '{"_meta":{"hostvars":{"web1":{"ansible_host":"h","vps_deploy_pubkey":"k"},"web2":{"vps_deploy_pubkey":"k"}}},"all":{"hosts":["web1","web2"]}}'
check "clean inventory: ok 2 hosts" '[ $rc -eq 0 ] && [ "$out" = "customer inventory ok 2 hosts" ]'
run '{"_meta":{"hostvars":{"web1":{"vps_deploy_pubkey":"k"},"web2":{}}},"all":{"hosts":["web1","web2"]}}'
check "no deploy key set: exit 2, one line naming host and vps_deploy_pubkey" '[ $rc -eq 2 ] && [ "$(echo "$out" | wc -l)" -eq 1 ] && echo "$out" | grep -q "^web2: vps_deploy_pubkey "'
DEF=$(sed -n 's/^vps_deploy_pubkey_file: *"\(.*\)".*/\1/p' "$HERE/roles/vps_deploy_user/defaults/main.yml")
run '{"_meta":{"hostvars":{"web1":{"vps_deploy_pubkey_file":"'"$DEF"'"}}},"all":{"hosts":["web1"]}}'
check "default key file: exit 2, names host and vps_deploy_pubkey_file" '[ -n "$DEF" ] && [ $rc -eq 2 ] && echo "$out" | grep -q "^web1: vps_deploy_pubkey_file "'
run '{"_meta":{"hostvars":{"web1":{"vps_deploy_pubkey_file":"~/.ssh/own.pub"}}},"all":{"hosts":["web1"]}}'
check "own key file: ok" '[ $rc -eq 0 ]'
run '{"_meta":{"hostvars":{"web1":{"vps_deploy_pubkey":"ssh-ed25519 AAA","vps_deploy_pubkey_file":"'"$DEF"'"}}},"all":{"hosts":["web1"]}}'
check "pubkey set wins over default file: ok" '[ $rc -eq 0 ]'
ADEF=$(sed -n 's/^vps_admin_keys_file: *"\(.*\)".*/\1/p' "$HERE/roles/vps_admin_user/defaults/main.yml")
run '{"_meta":{"hostvars":{"web1":{"vps_deploy_pubkey":"k","vps_admin_user":"bob"}}},"all":{"hosts":["web1"]}}'
check "admin user, no keys file: exit 2, one line naming host and vps_admin_keys_file" '[ $rc -eq 2 ] && [ "$(echo "$out" | wc -l)" -eq 1 ] && echo "$out" | grep -q "^web1: vps_admin_keys_file "'
run '{"_meta":{"hostvars":{"web1":{"vps_deploy_pubkey":"k","vps_admin_user":"bob","vps_admin_keys_file":"'"$ADEF"'"}}},"all":{"hosts":["web1"]}}'
check "admin keys file is the default: exit 2, one line naming host and vps_admin_keys_file" '[ -n "$ADEF" ] && [ $rc -eq 2 ] && [ "$(echo "$out" | wc -l)" -eq 1 ] && echo "$out" | grep -q "^web1: vps_admin_keys_file "'
run '{"_meta":{"hostvars":{"web1":{"vps_deploy_pubkey":"k","vps_admin_user":"bob","vps_admin_keys_file":"~/.ssh/bob.keys"}}},"all":{"hosts":["web1"]}}'
check "customer admin keys file: ok" '[ $rc -eq 0 ]'
for form in "$HOME/.ssh/authorized_keys" "~/.ssh/./authorized_keys"; do
  run '{"_meta":{"hostvars":{"web1":{"vps_deploy_pubkey":"k","vps_admin_user":"bob","vps_admin_keys_file":"'"$form"'"}}},"all":{"hosts":["web1"]}}'
  check "admin keys default as $form: exit 2, one line naming host and vps_admin_keys_file" '[ $rc -eq 2 ] && [ "$(echo "$out" | wc -l)" -eq 1 ] && echo "$out" | grep -q "^web1: vps_admin_keys_file "'
done
for form in "$HOME/.ssh/id_ed25519_vps2.pub" "~/.ssh/./id_ed25519_vps2.pub"; do
  run '{"_meta":{"hostvars":{"web1":{"vps_deploy_pubkey_file":"'"$form"'"}}},"all":{"hosts":["web1"]}}'
  check "deploy key default as $form: exit 2 naming vps_deploy_pubkey_file" '[ $rc -eq 2 ] && [ "$(echo "$out" | wc -l)" -eq 1 ] && echo "$out" | grep -q "^web1: vps_deploy_pubkey_file "'
done
out=$(ANSIBLE_INVENTORY_CMD="false" python3 -I "$S" 2>&1); rc=$?
check "unreadable inventory exits 3" '[ $rc -eq 3 ]'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
