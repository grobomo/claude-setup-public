#!/bin/bash
# Tests that vps_admin_user refuses Claude's own account name (#4385) and
# that quickstart step 7b tells the customer not to pick it.
# shellcheck disable=SC2034,SC2016,SC1091
. "$(dirname "$0")/../../../tests/lib/hermetic-header.sh"
HERE=$(cd "$(dirname "$0")/.." && pwd); ROOT=$(cd "$HERE/../.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -15; fail=$((fail+1)); fi; }
out=$(grep -n 'replace the word LOGIN' "$ROOT/wiki/howto/customer-quickstart.md")
check "1 step 7b LOGIN line names claude" 'echo "$out" | grep -q "not .claude."'
out=$(grep "not in \[" "$HERE/roles/vps_admin_user/tasks/main.yml")
check "1b role name rule lists vps_claude_user" 'echo "$out" | grep -q "vps_claude_user | default(.claude.)"'
if command -v ansible-playbook >/dev/null 2>&1; then
  printf 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPHONEKEYxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx phone\n' > "$T/keys.pub"
  printf -- '- hosts: localhost\n  connection: local\n  gather_facts: false\n  roles: [vps_admin_user]\n' > "$T/play.yml"
  run() { out=$(cd "$T" && ANSIBLE_ROLES_PATH=$HERE/roles ANSIBLE_NOCOLOR=1 ansible-playbook --check -i localhost, play.yml -e vps_admin_group=wheel -e vps_admin_keys_file="$T/keys.pub" "$@" 2>&1); rc=$?; }
  run -e vps_admin_user=claude
  check "2 name claude: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "Set vps_admin_user" && echo "$out" | grep -q claude'
  run -e vps_admin_user=ops -e vps_claude_user=ops
  check "3 vps_claude_user override as admin name: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "Set vps_admin_user"'
  run -e vps_admin_user=boss
  check "4 normal name: not refused by the name rule" '! echo "$out" | grep -q "Set vps_admin_user"'
else
  echo "SKIP  2-4 no ansible-playbook on this host"
fi
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
