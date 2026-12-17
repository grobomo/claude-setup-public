#!/bin/sh
# Tests role vps_deploy_user (#68 step c: key as a string, and the
# opt-in "any source" for a CI-held key). Run as root in a
# THROWAWAY container (CI: almalinux:10, debian:12): it creates
# an account and edits /etc/sudoers.d. Needs ansible-core.
# shellcheck disable=SC2016,SC2034
if [ "$(id -u)" != 0 ] || { [ ! -f /.dockerenv ] && [ ! -f /run/.containerenv ]; }; then
  echo "run as root in a container"; exit 2
fi
ROLES=$(cd "$(dirname "$0")/.." && pwd)/roles
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 2
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -15; fail=$((fail+1)); fi; }
K1="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFILEKEYxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx old"
K2="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICIKEYxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx ci"
echo "$K1" > key.pub
mkdir -p /etc/sudoers.d
cat > play.yml <<'P'
- hosts: localhost
  connection: local
  gather_facts: false
  roles: [vps_deploy_user]
P
run() { out=$(ANSIBLE_ROLES_PATH=$ROLES ANSIBLE_NOCOLOR=1 ansible-playbook -i localhost, play.yml -e vps_deploy_pubkey_file="$T/key.pub" "$@" 2>&1); rc=$?; }
AK=/home/deploy/.ssh/authorized_keys
OPT=no-agent-forwarding,no-port-forwarding,no-X11-forwarding

run
check "1 no from=, no opt-in: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "Set vps_deploy_from"'
run -e vps_deploy_from=203.0.113.5
check "2 file key + from=: one line" '[ $rc -eq 0 ] && grep -qxF "from=\"203.0.113.5\",$OPT $K1" $AK && [ "$(wc -l < $AK)" = 1 ]'
check "3 sudoers file made" '[ -f /etc/sudoers.d/90-deploy ]'
run -e vps_deploy_from=203.0.113.5
check "4 second run: nothing changed" '[ $rc -eq 0 ] && echo "$out" | grep -qE "changed=0 .*failed=0"'
run -e vps_deploy_from=203.0.113.5 -e "vps_deploy_pubkey='$K2'"
check "5 string key wins, old key gone" '[ $rc -eq 0 ] && grep -qxF "from=\"203.0.113.5\",$OPT $K2" $AK && ! grep -q old $AK'
run -e "vps_deploy_pubkey='$K2'" -e vps_deploy_key_any_source=true
check "6 any source: no from=, one line" '[ $rc -eq 0 ] && grep -qxF "$OPT $K2" $AK && [ "$(wc -l < $AK)" = 1 ]'
out=$(ANSIBLE_ROLES_PATH=$ROLES ANSIBLE_NOCOLOR=1 ansible-playbook -i localhost, play.yml -e vps_deploy_pubkey_file=/nonexistent.pub -e "vps_deploy_pubkey='$K2'" -e vps_deploy_key_any_source=true 2>&1); rc=$?
check "6b string key, no key file (CI): ok" '[ $rc -eq 0 ] && echo "$out" | grep -qE "changed=0 .*failed=0"'
run -e "vps_deploy_pubkey='not a key'" -e vps_deploy_from=203.0.113.5
check "7 string not a key: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "is not a public key"'
run -e '{"vps_deploy_from": "203.0.113.5\" evil"}'
check "8 bad from= text: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "Set vps_deploy_from"'
check "9 refusals left the file alone" 'grep -qxF "$OPT $K2" $AK'

rm -rf "$T"
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
